import unittest
import tempfile
from pathlib import Path
from unittest.mock import patch
import server

class BridgeTests(unittest.TestCase):
    def test_unicode_roundtrip(self):
        value = "Infernal Blow\n\u00e6\u00f8\u00e5\t"
        self.assertEqual(server.dec(server.enc(value)), value)

    def test_parse(self):
        request = "\n".join(["123-4-5","Editor",server.enc("/level 90"),
                             server.enc("Level 1"),server.enc("gem\tid\tFireball")])
        self.assertEqual(server.parse_request(request)[1:4], ("Editor","/level 90","Level 1"))

    def test_search(self):
        catalog = "node\t42\tFire Damage\nnode\t3\tCold Damage\ngem\t9\tFireball"
        self.assertEqual(server.search_catalog(catalog,"node: fire"),"node\t42\tFire Damage")

    def test_advisor_rejects_changes(self):
        with self.assertRaises(ValueError):
            server.validate_plan({"reply":"bad","actions":[["level","90"]]}, "Advisor")

    def test_unrecognized_action(self):
        with self.assertRaises(ValueError):
            server.validate_plan({"reply":"bad","actions":[["exec","anything"]]}, "Editor")

    def test_offline_plan(self):
        reply, actions = server.plan("Editor","/level 90","test","")
        self.assertEqual(actions,[["level","90"]])
        self.assertIn("test",server.plan("Advisor","/status","test","")[0])

    def test_search_then_plan(self):
        with patch.object(server, "call_model", side_effect=[
            {"search":["gem: fireball"]},
            {"reply":"found","actions":[["skill_group","0","Main","id"]]}
        ]) as mock:
            reply, actions = server.plan("Architect","build fireball","", "gem\tid\tFireball")
            self.assertEqual(actions[0][0],"skill_group")
            self.assertEqual(mock.call_count,2)

    def test_atomic(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "response"
            server.atomic(path,"one")
            server.atomic(path,"two")
            self.assertEqual(path.read_text(),"two")

if __name__ == "__main__":
    unittest.main()
