#include "api.h"
#include "keyboard.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>

PAD_Context pad;
int on_hdmi;

void LOG_note(int level, const char *fmt, ...) {
	va_list ap;
	(void)level;
	va_start(ap, fmt);
	vfprintf(stderr, fmt, ap);
	va_end(ap);
}

void Keyboard_init(void) {}

char *Keyboard_open(const char *prompt, size_t max_bytes) {
	(void)prompt;
	(void)max_bytes;
	return NULL;
}

void PWR_enableAutosleep(void) {}
void PWR_disableAutosleep(void) {}
void PWR_pinToCores(int core_type) { (void)core_type; }
