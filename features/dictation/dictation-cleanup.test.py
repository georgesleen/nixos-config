import importlib.util
import sys
import unittest

spec = importlib.util.spec_from_file_location("dictation_cleanup", sys.argv[1])
cleanup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cleanup)


class ChatHistoryTests(unittest.TestCase):
    def test_transcript_is_the_last_user_message(self):
        history = cleanup.chat_history("Um, hello there.")
        self.assertEqual(history[0]["role"], "system")
        self.assertEqual(history[-1], {"role": "user", "content": "Um, hello there."})

    def test_examples_alternate_user_and_assistant(self):
        roles = [message["role"] for message in cleanup.chat_history("x")[1:-1]]
        self.assertEqual(roles, ["user", "assistant"] * len(cleanup.EXAMPLES))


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


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1])
