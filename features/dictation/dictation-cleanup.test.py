import importlib.util
import sys
import unittest

spec = importlib.util.spec_from_file_location("dictation_cleanup", sys.argv[1])
cleanup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cleanup)


class ChatHistoryTests(unittest.TestCase):
    def test_transcript_is_the_last_user_message(self):
        for mode in cleanup.MODES.values():
            history = cleanup.chat_history(mode, "Um, hello there.")
            self.assertEqual(history[0], {"role": "system", "content": mode.system})
            self.assertEqual(history[-1], {"role": "user", "content": "Um, hello there."})

    def test_examples_alternate_user_and_assistant(self):
        for mode in cleanup.MODES.values():
            roles = [message["role"] for message in cleanup.chat_history(mode, "x")[1:-1]]
            self.assertEqual(roles, ["user", "assistant"] * len(mode.examples))


class RouteTests(unittest.TestCase):
    def test_cleanup_and_command_routes(self):
        self.assertEqual(set(cleanup.MODES), {"/cleanup", "/command"})
        self.assertIs(cleanup.MODES["/cleanup"].accept, cleanup.accepted_output)
        self.assertIs(cleanup.MODES["/command"].accept, cleanup.accepted_command)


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
        self.assertEqual(cleanup.accepted_command("x", "nmap -p- <host>\n"), "nmap -p- <host>")

    def test_code_fence_is_removed(self):
        self.assertEqual(
            cleanup.accepted_command("x", "```bash\nnmap -p- <host>\n```"), "nmap -p- <host>"
        )

    def test_prompt_sign_and_think_block_are_removed(self):
        self.assertEqual(
            cleanup.accepted_command("x", "<think></think>\n$ git status"), "git status"
        )

    def test_looping_command_is_rejected(self):
        looping = 'docker image prune --filter "dangling=true" --filter "dangling=true" --filter "dangling=true"'
        self.assertIsNone(cleanup.accepted_command("x", looping))

    def test_loop_inside_one_word_is_rejected(self):
        self.assertIsNone(cleanup.accepted_command("x", "nmap --open" + "-ports-all" * 10))

    def test_pipeline_with_some_repetition_is_kept(self):
        command = "find . -name '*.py' | xargs grep -l foo | xargs grep -l bar"
        self.assertEqual(cleanup.accepted_command("x", command), command)

    def test_empty_command_is_rejected(self):
        self.assertIsNone(cleanup.accepted_command("x", "```\n```"))


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1])
