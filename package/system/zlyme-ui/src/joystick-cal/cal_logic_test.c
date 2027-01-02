#include "cal_logic.h"

#include <stdio.h>
#include <string.h>

static int fail;

static void expect(int cond, const char *msg)
{
	if (!cond) {
		fprintf(stderr, "FAIL %s\n", msg);
		fail = 1;
	}
}

int main(void)
{
	cal_cfg cfg = { .x_min = 2, .x_max = 223, .x_zero = 103,
			.y_min = 25, .y_max = 239, .y_zero = 139 };
	cal_cap cap;
	const char *err = NULL;
	int i;

	expect(cal_cfg_ok(&cfg) == 0, "asymmetric ok");
	cfg.x_zero = 2;
	expect(cal_cfg_ok(&cfg) != 0, "center at min");
	cfg.x_zero = 223;
	expect(cal_cfg_ok(&cfg) != 0, "center at max");
	cfg.x_zero = 4;
	expect(cal_cfg_ok(&cfg) != 0, "side <= 2");
	cfg.x_zero = 300;
	expect(cal_cfg_ok(&cfg) != 0, "out of range");

	cal_cap_reset(&cap);
	for (i = 0; i < 10; i++)
		cal_cap_add_center(&cap, 100, 100);
	expect(cal_cap_finish(&cap, &cfg, &err) != 0, "no range");
	cal_cap_reset(&cap);
	for (i = 0; i < 25; i++)
		cal_cap_add_range(&cap, i < 12 ? 2 : 223, i < 12 ? 25 : 239);
	for (i = 0; i < 12; i++)
		cal_cap_add_center(&cap, 103 + (i == 11 ? 8 : 0), 139);
	expect(cal_center_window_stable(&cap) == 0, "unstable window");
	cal_center_window_reset(&cap);
	expect(cap.range_n == 25, "reset keeps range");
	expect(cap.zero_n == 0, "reset clears center");
	for (i = 0; i < 12; i++)
		cal_cap_add_center(&cap, 103, 139);
	expect(cal_center_window_stable(&cap) == 1, "stable window");
	expect(cal_cap_finish(&cap, &cfg, &err) == 0, "valid capture");
	cal_cap_reset(&cap);
	for (i = 0; i < 25; i++)
		cal_cap_add_range(&cap, i < 12 ? 10 : 49, i < 12 ? 10 : 49);
	expect(cal_range_ready(&cap) == 0, "span 39 rejected");
	cal_cap_reset(&cap);
	for (i = 0; i < 25; i++)
		cal_cap_add_range(&cap, i < 12 ? 10 : 50, i < 12 ? 10 : 50);
	expect(cal_range_ready(&cap) == 1, "span 40 accepted");

	cfg.x_min = 0;
	cfg.x_zero = 3;
	cfg.x_max = 255;
	cfg.y_min = 0;
	cfg.y_zero = 128;
	cfg.y_max = 255;
	expect(cal_cfg_ok(&cfg) == 0, "0..255 bounds");
	cfg.x_zero = 2;
	expect(cal_cfg_ok(&cfg) != 0, "side length 2");

	{
		const char *err = NULL;
		const char *ok =
			"x_min=2\nx_max=223\ny_min=25\ny_max=239\n"
			"x_zero=103\ny_zero=139\n";
		expect(cal_parse(ok, &cfg, &err) == 0, "parse ok");
		expect(cal_parse("x_max=223\ny_min=25\ny_max=239\n"
				 "x_zero=103\ny_zero=139\n",
				 &cfg, &err) != 0 &&
		       err && strcmp(err, "missing field") == 0,
		       "missing field");
		expect(cal_parse("x_min=2\nx_min=3\nx_max=223\ny_min=25\n"
				 "y_max=239\nx_zero=103\ny_zero=139\n",
				 &cfg, &err) != 0 &&
		       err && strcmp(err, "duplicate field") == 0,
		       "duplicate field");
		expect(cal_parse("x_min=abc\nx_max=223\ny_min=25\ny_max=239\n"
				 "x_zero=103\ny_zero=139\n",
				 &cfg, &err) != 0 &&
		       err && strcmp(err, "invalid field") == 0,
		       "invalid field");
	}

	cal_cap_reset(&cap);
	for (i = 0; i < 25; i++)
		cal_cap_add_range(&cap, i < 12 ? 2 : 223, i < 12 ? 25 : 239);
	for (i = 0; i < 4; i++)
		cal_cap_add_center(&cap, 103, 139);
	expect(cal_cap_finish(&cap, &cfg, &err) != 0, "few center samples");

	{
		int x, y;

		cal_map_stick(0, 25, 2, 49, 17, &x, &y);
		expect(x == 2 && y == 25, "left map XL/YL");
		cal_map_stick(1, 25, 2, 49, 17, &x, &y);
		expect(x == 17 && y == 49, "right map XR/YR");
	}

	return fail;
}
