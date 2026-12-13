"""Local-only checks with synthetic pixels and a simulated USB connection."""

from http.client import HTTPConnection
from io import BytesIO
import threading
import unittest
from unittest.mock import Mock, patch

from PIL import Image

import mirror


class MirrorTest(unittest.TestCase):
    def test_private_frames_and_stop(self):
        capture = Mock(return_value=Image.new("RGB", (640, 360), "green"))
        with mirror.Mirror(Mock(width=320, quality=82), capture) as server:
            worker = threading.Thread(target=server.serve_forever)
            worker.start()
            client = HTTPConnection(*server.server_address, timeout=3)
            try:
                def post(path, key):
                    client.request("POST", path, headers={"Authorization": "Bearer " + key})
                    response = client.getresponse()
                    self.assertEqual(response.getheader("Cache-Control"), "no-store")
                    return response.status, response.read()

                self.assertEqual(post("/frame", "wrong")[0], 403)
                self.assertEqual(post("/stop", "wrong")[0], 403)
                capture.assert_not_called()
                status, data = post("/frame", server.key)
                self.assertEqual(status, 200)
                self.assertEqual(Image.open(BytesIO(data)).size, (320, 180))
                self.assertEqual(post("/stop", server.key)[0], 204)
                self.assertTrue(server.stop.wait(1))
                self.assertEqual(post("/frame", server.key)[0], 410)
                capture.assert_called_once()
            finally:
                client.close()
                server.shutdown()
                worker.join()

    @patch("mirror.adb")
    def test_cleanup_after_error(self, adb):
        adb.side_effect = ["1234", "UsbFfs tcp:1234 tcp:5678", ""]
        with self.assertRaises(KeyboardInterrupt):
            with mirror.usb_link(5678):
                raise KeyboardInterrupt
        adb.assert_called_with("reverse", "--remove", "tcp:1234")

    @patch("mirror.adb")
    def test_leave_replaced_mapping_alone(self, adb):
        adb.side_effect = ["1234", "UsbFfs tcp:1234 tcp:9999"]
        with mirror.usb_link(5678):
            pass
        self.assertEqual(adb.call_count, 2)


if __name__ == "__main__":
    unittest.main()
