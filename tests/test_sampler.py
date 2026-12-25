import json
import os
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import sampler


class SavedTemperatures(unittest.TestCase):
    def read(self, text, age=0):
        with tempfile.TemporaryDirectory() as root:
            path = root + "/temperatures.json"
            with open(path, "w") as handle:
                handle.write(text)
            os.utime(path, (time.time() - age,) * 2)
            return sampler.saved_temperatures(path)

    def test_file(self):
        self.assertEqual(self.read('{"celsius": [46.5, 40]}'), [46.5, 40])
        self.assertEqual(self.read('{"celsius": [null, "9", true, 900, 40.5]}'), [None, None, None, None, 40.5])

    def test_no_use(self):
        self.assertEqual(sampler.saved_temperatures("/nowhere"), [])
        for text in ("", "{", "[]", "{}", '{"celsius": 5}', '{"celsius": {"a": 1}}'):
            self.assertEqual(self.read(text), [])

    def test_old_numbers_are_not_shown_as_current(self):
        self.assertEqual(self.read('{"celsius": [46.5]}', age=60), [])

    def test_more_than_two_modules(self):
        self.assertEqual(sampler.in_pair([40, 41]), [40, 41])
        self.assertEqual(sampler.in_pair([40, 41, 55, None]), [40, 55])
        self.assertEqual(sampler.in_pair([40, None, None]), [40, None])


class Card(unittest.TestCase):
    def card(self, asleep=False, draws_screen=False):
        card = sampler.Nvidia(1000)
        card.draws_screen = draws_screen
        card.asleep = lambda: asleep
        self.calls = []
        card.start = lambda: self.calls.append("follow")
        card.ask_once = lambda: self.calls.append("once")
        return card

    def test_a_sleeping_card_is_never_asked(self):
        for watched in (True, False):
            self.assertEqual(self.card(asleep=True).sample(watched), sampler.Nvidia.ASLEEP)
            self.assertEqual(self.calls, [])

    def test_unwatched_it_is_asked_rarely(self):
        card = self.card()
        for _ in range(5):
            card.sample(False)
        time.sleep(0.05)
        self.assertEqual(self.calls, ["once"])

    def test_watched_or_drawing_the_screen_it_is_followed(self):
        self.card().sample(True)
        self.assertEqual(self.calls, ["follow"])
        self.card(draws_screen=True).sample(False)
        self.assertEqual(self.calls, ["follow"])


if __name__ == "__main__":
    unittest.main()
