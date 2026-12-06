from __future__ import annotations

import unittest

from system_fps_show import thermal


class ThermalTest(unittest.TestCase):
    def test_cpu_frequency_shape(self) -> None:
        data = thermal.cpu_frequency()
        self.assertIn("frequency_mhz", data)
        self.assertIn("frequency_max_mhz", data)
        self.assertIn("frequency_cap_mhz", data)
        self.assertIn("governor", data)
        if data["frequency_max_mhz"] is not None:
            self.assertGreater(data["frequency_max_mhz"], 0)

    def test_disk_temperature_shape(self) -> None:
        for item in thermal.disk_temperatures():
            self.assertIn("name", item)
            self.assertIn("temperature_c", item)
            self.assertGreater(item["temperature_c"], 0)
            self.assertLess(item["temperature_c"], 200)

    def test_gpu_frequency_is_none_or_positive(self) -> None:
        value = thermal.gpu_frequency("card0", "intel")
        if value is not None:
            self.assertGreater(value, 0)

    def test_cpu_temperature_range(self) -> None:
        reading = thermal.cpu_temperature()
        if reading is not None:
            self.assertGreater(reading.celsius, 0)
            self.assertLess(reading.celsius, 150)


if __name__ == "__main__":
    unittest.main()
