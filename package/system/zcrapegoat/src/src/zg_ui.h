/* SPDX-License-Identifier: MIT
 *
 * ZcrapeGoat standalone SDL2/SDL2_ttf/SDL2_image UI layer.
 * Replaces Apostrophe and NextUI font/theme coupling with a self-contained
 * Zlyme presentation boundary (640x480 logical, Tokyo Night dark palette,
 * InputPlumber virtual gamepad + keyboard navigation).
 */
#ifndef ZG_UI_H
#define ZG_UI_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include <SDL2/SDL.h>

#define AP_OK        0
#define AP_CANCELLED 1
#define AP_ERROR    -1

#ifndef AP_PLATFORM_NAME
#define AP_PLATFORM_NAME "my355"
#endif

typedef enum {
	AP_BTN_NONE = 0,
	AP_BTN_A,
	AP_BTN_B,
	AP_BTN_X,
	AP_BTN_Y,
	AP_BTN_L1,
	AP_BTN_R1,
	AP_BTN_START,
	AP_BTN_SELECT
} ap_button;

typedef enum {
	AP_CLOCK_HIDE = 0,
	AP_CLOCK_SHOW = 1
} ap_clock_mode;

typedef enum {
	AP_CPU_SPEED_DEFAULT = 0
} ap_cpu_speed;

typedef enum {
	AP_ACTION_NONE = 0,
	AP_ACTION_SELECTED,
	AP_ACTION_TRIGGERED,
	AP_ACTION_SECONDARY_TRIGGERED,
	AP_ACTION_TERTIARY_TRIGGERED,
	AP_ACTION_CONFIRMED
} ap_action;

typedef enum {
	AP_OPT_STANDARD = 0,
	AP_OPT_CLICKABLE = 1
} ap_option_type;

typedef enum {
	AP_SECTION_INFO = 0,
	AP_SECTION_DESCRIPTION,
	AP_SECTION_IMAGE
} ap_detail_section_type;

typedef enum {
	AP_DETAIL_NONE = 0,
	AP_DETAIL_ACTION
} ap_detail_action;

typedef enum {
	AP_QUEUE_PENDING = 0,
	AP_QUEUE_RUNNING,
	AP_QUEUE_DONE,
	AP_QUEUE_FAILED,
	AP_QUEUE_SKIPPED
} ap_queue_status;

typedef enum {
	AP_KB_GENERAL = 0
} ap_keyboard_mode;

typedef enum {
	AP_FILE_PICKER_FILES = 0,
	AP_FILE_PICKER_DIRS = 1
} ap_file_picker_mode;

typedef struct {
	const char *window_title;
	const char *log_path;
	const char *font_path;
	bool is_nextui;
	ap_cpu_speed cpu_speed;
} ap_config;

typedef struct {
	ap_button button;
	const char *label;
	bool is_confirm;
} ap_footer_item;

typedef struct {
	ap_clock_mode show_clock;
	bool show_battery;
	bool show_wifi;
} ap_status_bar_opts;

typedef struct {
	const char *message;
	const ap_footer_item *footer;
	int footer_count;
} ap_message_opts;

typedef struct {
	bool confirmed;
} ap_confirm_result;

typedef struct {
	const char *label;
	const char *trailing_text;
	const char *help_text;
	void *metadata;
} ap_list_item;

typedef struct {
	const char *title;
	ap_list_item *items;
	int item_count;
	int initial_index;
	int visible_start_index;
	ap_button action_button;
	ap_button secondary_action_button;
	ap_button tertiary_action_button;
	ap_button reorder_button;
	const char *help_text;
	const ap_footer_item *footer;
	int footer_count;
	const ap_status_bar_opts *status_bar;
} ap_list_opts;

typedef struct {
	int selected_index;
	int visible_start_index;
	ap_action action;
	ap_list_item *items;
	int item_count;
} ap_list_result;

typedef struct {
	const char *label;
	const char *value;
} ap_option;

typedef struct {
	const char *label;
	ap_option_type type;
	ap_option *options;
	int option_count;
	int selected_option;
} ap_options_item;

typedef struct {
	const char *title;
	ap_options_item *items;
	int item_count;
	const ap_footer_item *footer;
	int footer_count;
	ap_button confirm_button;
	const ap_status_bar_opts *status_bar;
} ap_options_list_opts;

typedef struct {
	ap_action action;
	int focused_index;
	ap_options_item *items;
	int item_count;
} ap_options_list_result;

typedef struct {
	const char *label;
	const char *value;
} ap_detail_info_pair;

typedef struct {
	ap_detail_section_type type;
	const char *title;
	const char *description;
	const char *image_path;
	int image_w;
	int image_h;
	const ap_detail_info_pair *info_pairs;
	int info_count;
} ap_detail_section;

typedef struct {
	const char *title;
	const ap_detail_section *sections;
	int section_count;
	const ap_footer_item *footer;
	int footer_count;
	const ap_status_bar_opts *status_bar;
} ap_detail_opts;

typedef struct {
	ap_detail_action action;
} ap_detail_result;

typedef struct {
	char title[256];
	char subtitle[256];
	char status_text[64];
	ap_queue_status status;
	float progress;
	void *userdata;
} ap_queue_item;

typedef int (*ap_queue_snapshot_fn)(ap_queue_item *buf, int max, void *userdata);
typedef void (*ap_queue_detail_fn)(const ap_queue_item *item, void *userdata);
typedef void (*ap_queue_action_fn)(void *userdata);

typedef struct {
	const char *title;
	ap_queue_snapshot_fn snapshot;
	int max_items;
	const ap_status_bar_opts *status_bar;
	void *userdata;
	ap_queue_detail_fn on_detail;
	ap_queue_action_fn on_cancel;
	ap_queue_action_fn on_clear;
	const char *filter_labels[4];
} ap_queue_opts;

typedef struct {
	const char *message;
	bool show_progress;
	float *progress;
} ap_process_opts;

typedef struct {
	char text[512];
} ap_keyboard_result;

typedef struct {
	const char *title;
	const char *initial_path;
	ap_file_picker_mode mode;
	bool allow_create;
	const ap_status_bar_opts *status_bar;
} ap_file_picker_opts;

typedef struct {
	char path[1024];
} ap_file_picker_result;

int ap_init(const ap_config *cfg);
void ap_quit(void);
int ap_get_screen_width(void);
int ap_get_screen_height(void);
int ap_scale(int px);

ap_list_opts ap_list_default_opts(const char *title, ap_list_item *items, int count);
ap_file_picker_opts ap_file_picker_default_opts(const char *title);

int ap_confirmation(const ap_message_opts *opts, ap_confirm_result *result);
int ap_list(const ap_list_opts *opts, ap_list_result *result);
int ap_options_list(const ap_options_list_opts *opts, ap_options_list_result *result);
int ap_detail_screen(const ap_detail_opts *opts, ap_detail_result *result);
int ap_queue_viewer(const ap_queue_opts *opts);
int ap_process_message(const ap_process_opts *opts, int (*worker)(void *), void *userdata);
int ap_keyboard(const char *initial_text, const char *hint, ap_keyboard_mode mode,
                ap_keyboard_result *result);
int ap_file_picker(const ap_file_picker_opts *opts, ap_file_picker_result *result);

#endif /* ZG_UI_H */
