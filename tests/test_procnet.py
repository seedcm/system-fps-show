from __future__ import annotations

import unittest

from system_fps_show import procnet


SAMPLE = """State Recv-Q Send-Q Local Address:Port Peer Address:Port Process
ESTAB 0 0 127.0.0.1:1000 127.0.0.1:2000 users:(("game",pid=4242,fd=3))
\t bbr bytes_sent:1000 bytes_received:2000
ESTAB 0 0 127.0.0.1:1001 127.0.0.1:2001 users:(("game",pid=4242,fd=4))
\t bbr bytes_sent:500 bytes_received:700
ESTAB 0 0 127.0.0.1:1002 127.0.0.1:2002 users:(("other",pid=99,fd=5))
\t bbr bytes_sent:9000 bytes_received:9000
"""


class ProcNetTest(unittest.TestCase):
    def test_parses_and_sums_by_pid(self) -> None:
        totals = procnet.parse_ss_tcp(SAMPLE)
        self.assertEqual(totals[4242], (1500, 2700, 2))
        self.assertEqual(totals[99], (9000, 9000, 1))

    def test_meter_returns_only_focused_pids(self) -> None:
        meter = procnet.ProcessNetworkMeter(interval_s=0.2)
        meter._rates = {4242: (100.0, 50.0), 99: (10.0, 10.0)}
        meter._sockets = {4242: 2, 99: 1}
        meter._last_scan_ns = 1
        result = meter.sample([4242], 1)
        self.assertEqual(result["scope"], "process")
        self.assertEqual(result["sockets"], 2)
        self.assertEqual(result["rx_bps"], 100.0)
        self.assertEqual(result["tx_bps"], 50.0)
        self.assertEqual(result["network_pids"], [4242])
        self.assertEqual(len(result["processes"]), 1)
        self.assertEqual(result["processes"][0]["pid"], 4242)


if __name__ == "__main__":
    unittest.main()
