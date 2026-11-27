import sys
from pathlib import Path
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from profile_colors import configure_profile_test, recording_started


class ColorProfileTests(unittest.TestCase):
    def test_profile_selects_renamed_test_and_preserves_host_environment(self):
        target = {
            'OnlyTestIdentifiers': ['OtherTests'],
            'SkipTestIdentifiers': ['TabBarColorAttributionTests'],
            'TestingEnvironmentVariables': {'DYLD_FRAMEWORK_PATH': '/products'},
        }
        configure_profile_test(target, 'testWorkloadColorsOff', 'token')
        self.assertEqual(target['OnlyTestIdentifiers'], ['TabBarColorAttributionTests/testWorkloadColorsOff'])
        self.assertNotIn('SkipTestIdentifiers', target)
        self.assertEqual(target['TestingEnvironmentVariables']['DYLD_FRAMEWORK_PATH'], '/products')
        for key in ('EnvironmentVariables', 'TestingEnvironmentVariables'):
            self.assertEqual(target[key]['SP_P5C2_HANDSHAKE'], '1')
            self.assertEqual(target[key]['SP_P5C2_TOKEN'], 'token')

    def test_waits_for_recording_prompt(self):
        self.assertFalse(recording_started('Starting recording...'))
        self.assertTrue(recording_started('Starting recording...\nCtrl-C to stop the recording'))

    def test_disconnect_precedes_prompt_even_if_tool_reports_success(self):
        log = ('Starting recording...\nDevice got disconnected, ending recording...\n'
               'Ctrl-C to stop the recording\nRecording completed. Saving output file...')
        with self.assertRaises(RuntimeError):
            recording_started(log)


if __name__ == '__main__':
    unittest.main()
