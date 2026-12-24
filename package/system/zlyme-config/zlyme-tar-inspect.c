/* Inspect ustar/GNU tar headers. Prints: kind size name
 * Does not extract. Original work, MIT.
 *
 * BusyBox 1.38.0 tar treats the first empty header as skippable and ends
 * only on the second consecutive empty header. A short read is a corrupt
 * archive. This inspector follows that termination rule and refuses a
 * truncated payload.
 */
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

static int parse_octal(const char *s, size_t n, unsigned long *out)
{
	unsigned long v = 0;
	size_t i;
	int seen = 0;
	for (i = 0; i < n; i++) {
		if (s[i] == '\0' || s[i] == ' ')
			continue;
		if (s[i] < '0' || s[i] > '7')
			return -1;
		seen = 1;
		if (v > (~0UL >> 3))
			return -1;
		v = (v << 3) + (unsigned long)(s[i] - '0');
	}
	if (!seen)
		v = 0;
	*out = v;
	return 0;
}

static int checksum_ok(const unsigned char *hdr)
{
	unsigned long want = 0;
	unsigned long got = 0;
	size_t i;
	if (parse_octal((const char *)hdr + 148, 8, &want) != 0)
		return 0;
	for (i = 0; i < 512; i++) {
		if (i >= 148 && i < 156)
			got += 32;
		else
			got += hdr[i];
	}
	return got == want;
}

static int name_ok(const char *name)
{
	const unsigned char *p;
	if (name[0] == '\0')
		return 0;
	for (p = (const unsigned char *)name; *p; p++) {
		if (*p < 32 || *p == 127)
			return 0;
	}
	return 1;
}

static int skip_payload(FILE *f, unsigned long sz, long file_size)
{
	unsigned long blocks = (sz + 511UL) / 512UL;
	long need;
	long pos;
	if (blocks > (unsigned long)(LONG_MAX / 512L))
		return -1;
	need = (long)(blocks * 512UL);
	pos = ftell(f);
	if (pos < 0 || need < 0 || pos > file_size || need > file_size - pos)
		return -1;
	if (need > 0 && fseek(f, need, SEEK_CUR) != 0)
		return -1;
	return 0;
}

static int read_payload_name(FILE *f, unsigned long sz, char *name, size_t cap, long file_size)
{
	if (sz == 0 || sz >= cap)
		return -1;
	if (fread(name, 1, sz, f) != sz)
		return -1;
	name[sz] = '\0';
	if (!name_ok(name))
		return -1;
	if (sz % 512UL != 0) {
		unsigned long pad = 512UL - (sz % 512UL);
		long pos = ftell(f);
		if (pos < 0 || (long)pad > file_size - pos)
			return -1;
		if (fseek(f, (long)pad, SEEK_CUR) != 0)
			return -1;
	}
	return 0;
}

int main(int argc, char **argv)
{
	FILE *f;
	unsigned char hdr[512];
	char long_name[4096];
	int have_long = 0;
	int saw_empty = 0;
	long file_size;
	if (argc != 2)
		return 2;
	f = fopen(argv[1], "rb");
	if (!f)
		return 1;
	if (fseek(f, 0, SEEK_END) != 0) {
		fclose(f);
		return 1;
	}
	file_size = ftell(f);
	if (file_size < 0 || fseek(f, 0, SEEK_SET) != 0) {
		fclose(f);
		return 1;
	}
	long_name[0] = '\0';
	for (;;) {
		char name[4096];
		char prefix[156];
		unsigned long sz;
		const char *kind;
		size_t n = fread(hdr, 1, 512, f);
		int empty = 1;
		size_t i;
		if (n == 0) {
			/* BusyBox requires two consecutive empty headers. */
			fclose(f);
			return 1;
		}
		if (n != 512) {
			fclose(f);
			return 1;
		}
		for (i = 0; i < 512; i++) {
			if (hdr[i] != 0) {
				empty = 0;
				break;
			}
		}
		if (empty) {
			if (saw_empty)
				break;
			saw_empty = 1;
			continue;
		}
		saw_empty = 0;
		if (!checksum_ok(hdr)) {
			fclose(f);
			return 1;
		}
		if (memcmp(hdr + 257, "ustar", 5) != 0) {
			fclose(f);
			return 1;
		}
		if (parse_octal((const char *)hdr + 124, 12, &sz) != 0) {
			fclose(f);
			return 1;
		}
		if (hdr[156] == 'L') {
			if (read_payload_name(f, sz, long_name, sizeof(long_name), file_size) != 0) {
				fclose(f);
				return 1;
			}
			have_long = 1;
			continue;
		}
		if (hdr[156] == 'K' || hdr[156] == 'x' || hdr[156] == 'g') {
			fclose(f);
			return 1;
		}
		if (have_long) {
			memcpy(name, long_name, sizeof(name));
			have_long = 0;
		} else {
			memcpy(name, hdr, 100);
			name[100] = '\0';
			memcpy(prefix, hdr + 345, 155);
			prefix[155] = '\0';
			if (prefix[0] != '\0') {
				char joined[4096];
				if (snprintf(joined, sizeof(joined), "%s/%s", prefix, name) >= (int)sizeof(joined)) {
					fclose(f);
					return 1;
				}
				memcpy(name, joined, sizeof(name));
			}
		}
		{
			size_t nlen = strlen(name);
			if (nlen > 1 && name[nlen - 1] == '/')
				name[nlen - 1] = '\0';
		}
		if (!name_ok(name)) {
			fclose(f);
			return 1;
		}
		switch (hdr[156]) {
		case 0:
		case '0':
		case '7':
			kind = "file";
			break;
		case '5':
			kind = "dir";
			break;
		case '1':
			kind = "hardlink";
			break;
		case '2':
			kind = "symlink";
			break;
		default:
			kind = "special";
			break;
		}
		printf("%s %lu %s\n", kind, sz, name);
		if (skip_payload(f, sz, file_size) != 0) {
			fclose(f);
			return 1;
		}
	}
	fclose(f);
	return 0;
}
