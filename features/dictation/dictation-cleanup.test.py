import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("dictation_cleanup", sys.argv[1])
cleanup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cleanup)


class ChatHistoryTests(unittest.TestCase):
    def test_message_is_the_last_user_message(self):
        history = cleanup.chat_history("System.", [("a", "b")], "Um, hello there.")
        self.assertEqual(history[0], {"role": "system", "content": "System."})
        self.assertEqual(history[-1], {"role": "user", "content": "Um, hello there."})

    def test_examples_alternate_user_and_assistant(self):
        history = cleanup.chat_history("S", cleanup.COMMAND_EXAMPLES, "x")
        roles = [message["role"] for message in history[1:-1]]
        self.assertEqual(roles, ["user", "assistant"] * len(cleanup.COMMAND_EXAMPLES))


class FakeModel:
    """Answers generate calls in order and records each request."""

    def __init__(self, *outputs):
        self.outputs = list(outputs)
        self.requests = []

    def __call__(self, history, max_new_tokens):
        self.requests.append(history)
        return self.outputs.pop(0)


def pages(tmp, **files):
    for path, text in files.items():
        page = Path(tmp) / f"{path}.md"
        page.parent.mkdir(parents=True, exist_ok=True)
        page.write_text(text)
    return tmp


class PageNamesTests(unittest.TestCase):
    def test_subcommand_page_comes_first(self):
        self.assertEqual(
            cleanup.page_names("sudo docker image prune -a"), ["docker-image", "docker"]
        )

    def test_flag_is_not_a_subcommand(self):
        self.assertEqual(cleanup.page_names("nmap -p- <host>"), ["nmap"])

    def test_env_assignment_and_path_are_skipped(self):
        self.assertEqual(cleanup.page_names("LC_ALL=C /usr/bin/sort"), ["sort"])

    def test_empty_command_has_no_pages(self):
        self.assertEqual(cleanup.page_names("sudo"), [])


class ReferencePageTests(unittest.TestCase):
    def test_linux_page_wins_over_common(self):
        with tempfile.TemporaryDirectory() as tmp:
            pages(tmp, **{"linux/ps": "linux", "common/ps": "common"})
            self.assertEqual(cleanup.reference_page(tmp, "ps aux"), "linux")

    def test_falls_back_to_tool_page(self):
        with tempfile.TemporaryDirectory() as tmp:
            pages(tmp, **{"common/docker": "docker"})
            self.assertEqual(cleanup.reference_page(tmp, "docker image prune"), "docker")

    def test_unknown_tool_has_no_page(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertIsNone(cleanup.reference_page(tmp, "frobnicate"))


class CommandTests(unittest.TestCase):
    def test_draft_is_revised_against_the_page(self):
        with tempfile.TemporaryDirectory() as tmp:
            pages(tmp, **{"common/nmap": "- Scan all ports:\n`nmap -p- {{host}}`"})
            model = FakeModel("nmap --all-ports <host>", "nmap -p- <host>")
            self.assertEqual(cleanup.command(model, "Map all ports.", tmp), "nmap -p- <host>")
            self.assertIn("nmap -p- {{host}}", model.requests[1][-1]["content"])

    def test_draft_without_a_page_is_kept(self):
        with tempfile.TemporaryDirectory() as tmp:
            model = FakeModel("frobnicate --all")
            self.assertEqual(cleanup.command(model, "x", tmp), "frobnicate --all")
            self.assertEqual(len(model.requests), 1)

    def test_rejected_revision_keeps_the_draft(self):
        with tempfile.TemporaryDirectory() as tmp:
            pages(tmp, **{"common/nmap": "page"})
            model = FakeModel("nmap -p- <host>", "")
            self.assertEqual(cleanup.command(model, "x", tmp), "nmap -p- <host>")

    def test_rejected_draft_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertIsNone(cleanup.command(FakeModel("```\n```"), "x", tmp))


class CleanupTests(unittest.TestCase):
    def test_cleanup_uses_the_cleanup_prompt(self):
        model = FakeModel("Send it Friday.")
        self.assertEqual(cleanup.cleanup(model, "Um, send it Friday."), "Send it Friday.")
        self.assertEqual(model.requests[0][0]["content"], cleanup.CLEANUP_SYSTEM)


class ResponseBudgetTests(unittest.TestCase):
    def test_short_transcripts_get_room_for_formatting(self):
        self.assertEqual(cleanup.response_budget("x" * 40), 52)

    def test_budget_is_capped(self):
        self.assertEqual(cleanup.response_budget("x" * 2000), 256)


class AcceptedOutputTests(unittest.TestCase):
    def test_cleanup_is_accepted_and_stripped(self):
        self.assertEqual(
            cleanup.accepted_output("Um, send it Friday.", "  Send it Friday.\n"),
            "Send it Friday.",
        )

    def test_think_block_is_removed(self):
        self.assertEqual(
            cleanup.accepted_output("Send it.", "<think>\n\n</think>\n\nSend it."),
            "Send it.",
        )

    def test_empty_output_is_rejected(self):
        self.assertIsNone(cleanup.accepted_output("Send it.", "<think></think>  "))

    def test_answer_much_longer_than_transcript_is_rejected(self):
        answer = "The post office usually closes at 5 PM on weekdays. " * 3
        self.assertIsNone(cleanup.accepted_output("When does the post office close?", answer))

    def test_list_formatting_growth_is_allowed(self):
        transcript = "Things to buy are solder wick, flux, and resistors."
        output = "Things to buy:\n- solder wick\n- flux\n- resistors"
        self.assertEqual(cleanup.accepted_output(transcript, output), output)


class AcceptedCommandTests(unittest.TestCase):
    def test_bare_command_is_kept(self):
        self.assertEqual(cleanup.accepted_command("nmap -p- <host>\n"), "nmap -p- <host>")

    def test_code_fence_is_removed(self):
        self.assertEqual(
            cleanup.accepted_command("```bash\nnmap -p- <host>\n```"), "nmap -p- <host>"
        )

    def test_prompt_sign_and_think_block_are_removed(self):
        self.assertEqual(
            cleanup.accepted_command("<think></think>\n$ git status"), "git status"
        )

    def test_looping_command_is_rejected(self):
        looping = 'docker image prune --filter "dangling=true" --filter "dangling=true" --filter "dangling=true"'
        self.assertIsNone(cleanup.accepted_command(looping))

    def test_loop_inside_one_word_is_rejected(self):
        self.assertIsNone(cleanup.accepted_command("nmap --open" + "-ports-all" * 10))

    def test_pipeline_with_some_repetition_is_kept(self):
        command = "find . -name '*.py' | xargs grep -l foo | xargs grep -l bar"
        self.assertEqual(cleanup.accepted_command(command), command)

    def test_empty_command_is_rejected(self):
        self.assertIsNone(cleanup.accepted_command("```\n```"))


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1])
