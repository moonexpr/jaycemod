import unittest

from luals_meta import globals_of, meta


class GlobalsOf(unittest.TestCase):
    def test_a_namespace_and_its_twins(self):
        index = 'local list = Namespace ("list")\nTwin (list, "queue",    require ("foundation.list.queue"))\n'
        self.assertEqual(globals_of(index), (["list"], [("list.queue", "foundation.list.queue")]))

    def test_a_twin_on_the_globals_is_a_plain_global(self):
        index = 'Twin (_G, "transaction", require ("foundation.transaction"))\n'
        self.assertEqual(globals_of(index), ([], [("transaction", "foundation.transaction")]))

    def test_a_line_of_another_shape_is_refused(self):
        with self.assertRaises(ValueError):
            globals_of('local list = Namespace ("list")\nTwin (list, "queue", Loader ())\n')


class Meta(unittest.TestCase):
    def test_a_meta_file_assigning_each_module(self):
        text = meta([(["list"], [("list.queue", "foundation.list.queue")])])
        self.assertTrue(text.startswith("---@meta\n"))
        self.assertIn("list = list or {}\n", text)
        self.assertIn('list.queue = require ("foundation.list.queue")\n', text)


if __name__ == "__main__":
    unittest.main()
