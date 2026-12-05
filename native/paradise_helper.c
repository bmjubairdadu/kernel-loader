#include <stdint.h>
#include <stddef.h>

#define __NR_ioctl        29L
#define __NR_openat       56L
#define __NR_close        57L
#define __NR_read         63L
#define __NR_write        64L
#define __NR_exit_group   94L
#define __NR_init_module  105L
#define __NR_reboot       142L
#define __NR_getpid       172L
#define __NR_munmap       215L
#define __NR_mmap         222L

#define PROT_READ         1
#define PROT_WRITE        2
#define MAP_PRIVATE       0x02
#define MAP_ANONYMOUS     0x20

#define AT_FDCWD          (-100L)
#define O_RDWR            2L

#define PARADISE_SUPERCALL_MAGIC1 0x7a3b9c4dU
#define PARADISE_SUPERCALL_MAGIC2 0x2f8e1d6bU

#define LEGACY_IOCTL_READ_MEM     0x801UL
#define LEGACY_IOCTL_WRITE_MEM    0x802UL
#define LEGACY_IOCTL_MOD_BASE     0x803UL

struct legacy_copy_mem {
	int32_t pid;
	uint32_t pad;
	uint64_t addr;
	uint64_t buffer;
	uint64_t size;
};

struct legacy_mod_base {
	int32_t pid;
	uint32_t pad;
	uint64_t name;
	uint64_t base;
};

#define PARADISE_MOD_NAME_LEN  256
#define PARADISE_PROC_NAME_LEN 256

struct paradise_mem_read_req {
	int32_t pid;
	uint32_t pad;
	uint64_t addr;
	uint64_t buf;
	uint64_t size;
	uint64_t paddr;
};

struct paradise_mem_write_req {
	int32_t pid;
	uint32_t pad;
	uint64_t buf;
	uint64_t addr;
	uint64_t size;
	uint64_t paddr;
};

struct paradise_mod_base_req {
	int32_t pid;
	char name[PARADISE_MOD_NAME_LEN];
	uint32_t pad0;
	uint64_t base;
	uint64_t end;
	uint32_t flags;
	uint32_t pad1;
};

struct paradise_find_proc_req {
	int32_t pid;
	char name[PARADISE_PROC_NAME_LEN];
};

#define PARADISE_IOCTL_READ_MEM     0xc0285709UL
#define PARADISE_IOCTL_GET_MOD_BASE 0xc120570aUL
#define PARADISE_IOCTL_FIND_PROC    0xc104570bUL
#define PARADISE_IOCTL_WRITE_MEM    0xc028570cUL

static inline long sys0(long nr)
{
	register long x8 __asm__("x8") = nr;
	register long x0 __asm__("x0");
	__asm__ volatile("svc #0" : "=r"(x0) : "r"(x8) : "memory", "cc");
	return x0;
}

static inline long sys1(long nr, long a0)
{
	register long x8 __asm__("x8") = nr;
	register long x0 __asm__("x0") = a0;
	__asm__ volatile("svc #0" : "+r"(x0) : "r"(x8) : "memory", "cc");
	return x0;
}

static inline long sys2(long nr, long a0, long a1)
{
	register long x8 __asm__("x8") = nr;
	register long x0 __asm__("x0") = a0;
	register long x1 __asm__("x1") = a1;
	__asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1) : "memory", "cc");
	return x0;
}

static inline long sys3(long nr, long a0, long a1, long a2)
{
	register long x8 __asm__("x8") = nr;
	register long x0 __asm__("x0") = a0;
	register long x1 __asm__("x1") = a1;
	register long x2 __asm__("x2") = a2;
	__asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory", "cc");
	return x0;
}

static inline long sys4(long nr, long a0, long a1, long a2, long a3)
{
	register long x8 __asm__("x8") = nr;
	register long x0 __asm__("x0") = a0;
	register long x1 __asm__("x1") = a1;
	register long x2 __asm__("x2") = a2;
	register long x3 __asm__("x3") = a3;
	__asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory", "cc");
	return x0;
}

static inline long sys6(long nr, long a0, long a1, long a2, long a3, long a4, long a5)
{
	register long x8 __asm__("x8") = nr;
	register long x0 __asm__("x0") = a0;
	register long x1 __asm__("x1") = a1;
	register long x2 __asm__("x2") = a2;
	register long x3 __asm__("x3") = a3;
	register long x4 __asm__("x4") = a4;
	register long x5 __asm__("x5") = a5;
	__asm__ volatile("svc #0"
			 : "+r"(x0)
			 : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5)
			 : "memory", "cc");
	return x0;
}

void *memset(void *s, int c, size_t n)
{
	volatile uint8_t *b = (volatile uint8_t *)s;
	while (n--)
		*b++ = (uint8_t)c;
	return s;
}

void *memcpy(void *dst, const void *src, size_t n)
{
	uint8_t *d = (uint8_t *)dst;
	const uint8_t *s = (const uint8_t *)src;
	while (n--)
		*d++ = *s++;
	return dst;
}

static void mem_zero(void *p, size_t n)
{
	memset(p, 0, n);
}

static void mem_copy(void *dst, const void *src, size_t n)
{
	memcpy(dst, src, n);
}

static size_t str_len(const char *s)
{
	size_t n = 0;
	while (s && s[n])
		n++;
	return n;
}

static int str_eq(const char *a, const char *b)
{
	size_t i = 0;
	if (!a || !b)
		return 0;
	while (a[i] && b[i]) {
		if (a[i] != b[i])
			return 0;
		i++;
	}
	return a[i] == b[i];
}

static int parse_int(const char *s)
{
	long val = 0;
	if (!s || !*s)
		return -1;
	while (*s) {
		if (*s < '0' || *s > '9')
			return -1;
		val = val * 10 + (*s - '0');
		s++;
	}
	return (int)val;
}

static void write_str(const char *s)
{
	size_t len = str_len(s);
	size_t off = 0;
	while (off < len) {
		long w = sys3(__NR_write, 1, (long)(s + off), (long)(len - off));
		if (w <= 0)
			break;
		off += (size_t)w;
	}
}

static void write_u64_dec(uint64_t v)
{
	char buf[32];
	int idx = 31;
	buf[idx] = '\0';
	if (v == 0) {
		buf[--idx] = '0';
	} else {
		while (v > 0) {
			buf[--idx] = (char)('0' + (v % 10));
			v /= 10;
		}
	}
	write_str(&buf[idx]);
}

static void write_i64_dec(int64_t v)
{
	if (v < 0) {
		write_str("-");
		write_u64_dec((uint64_t)(-v));
	} else {
		write_u64_dec((uint64_t)v);
	}
}

static void write_u64_hex(uint64_t v)
{
	static const char hex[] = "0123456789abcdef";
	char buf[20];
	int idx = 19;
	buf[idx] = '\0';
	if (v == 0) {
		buf[--idx] = '0';
	} else {
		while (v > 0) {
			buf[--idx] = hex[v & 0xfU];
			v >>= 4;
		}
	}
	write_str("0x");
	write_str(&buf[idx]);
}

static void write_byte_hex(uint8_t b)
{
	static const char hex[] = "0123456789abcdef";
	char out[3];
	out[0] = hex[(b >> 4) & 0xfU];
	out[1] = hex[b & 0xfU];
	out[2] = '\0';
	write_str(out);
}

static int paradise_open_fd(long *err_out)
{
	int fd = -1;
	long rc = sys4(__NR_reboot,
		       (long)PARADISE_SUPERCALL_MAGIC1,
		       (long)PARADISE_SUPERCALL_MAGIC2,
		       0L,
		       (long)&fd);
	if (rc != 0 || fd < 0) {
		if (err_out)
			*err_out = (rc < 0) ? -rc : 2;
		return -1;
	}
	if (err_out)
		*err_out = 0;
	return fd;
}

static int paradise_get_mod_base(int fd, int32_t pid, const char *name, uint64_t *base_out, long *err_out)
{
	struct paradise_mod_base_req req;
	size_t i, n = str_len(name);
	long rc;

	mem_zero(&req, sizeof(req));
	req.pid = pid;
	for (i = 0; i < n && i < PARADISE_MOD_NAME_LEN - 1; i++)
		req.name[i] = name[i];
	req.flags = 0;

	rc = sys3(__NR_ioctl, fd, (long)PARADISE_IOCTL_GET_MOD_BASE, (long)&req);
	if (rc != 0 || req.base == 0) {
		if (err_out)
			*err_out = (rc < 0) ? -rc : 2;
		return -1;
	}
	*base_out = req.base;
	return 0;
}

static int paradise_read_mem(int fd, int32_t pid, uint64_t va, void *buf, uint64_t size, uint64_t *pa_out, long *err_out)
{
	struct paradise_mem_read_req req;
	long rc;

	mem_zero(&req, sizeof(req));
	req.pid = pid;
	req.addr = va;
	req.buf = (uint64_t)(uintptr_t)buf;
	req.size = size;

	rc = sys3(__NR_ioctl, fd, (long)PARADISE_IOCTL_READ_MEM, (long)&req);
	if (rc != 0) {
		if (err_out)
			*err_out = (rc < 0) ? -rc : 14;
		return -1;
	}
	if (pa_out)
		*pa_out = req.paddr;
	return 0;
}

static int paradise_write_mem(int fd, int32_t pid, uint64_t va, const void *buf, uint64_t size, uint64_t *pa_out, long *err_out)
{
	struct paradise_mem_write_req req;
	long rc;

	mem_zero(&req, sizeof(req));
	req.pid = pid;
	req.addr = va;
	req.buf = (uint64_t)(uintptr_t)buf;
	req.size = size;

	rc = sys3(__NR_ioctl, fd, (long)PARADISE_IOCTL_WRITE_MEM, (long)&req);
	if (rc != 0) {
		if (err_out)
			*err_out = (rc < 0) ? -rc : 14;
		return -1;
	}
	if (pa_out)
		*pa_out = req.paddr;
	return 0;
}

static int paradise_find_proc(int fd, const char *name, int32_t *pid_out)
{
	struct paradise_find_proc_req req;
	size_t i, n = str_len(name);
	long rc;

	mem_zero(&req, sizeof(req));
	for (i = 0; i < n && i < PARADISE_PROC_NAME_LEN - 1; i++)
		req.name[i] = name[i];

	rc = sys3(__NR_ioctl, fd, (long)PARADISE_IOCTL_FIND_PROC, (long)&req);
	if (rc != 0 || req.pid <= 0)
		return -1;
	*pid_out = req.pid;
	return 0;
}

static int32_t resolve_libc_target_pid(int fd, int32_t hint_pid)
{
	static const char *const candidates[] = {
		"system_server",
		"surfaceflinger",
		"zygote64",
		"logd",
		NULL
	};
	int32_t found = 0;
	int i;

	if (hint_pid > 0)
		return hint_pid;
	for (i = 0; candidates[i] != NULL; i++) {
		if (paradise_find_proc(fd, candidates[i], &found) == 0 && found > 0)
			return found;
	}
	return 0;
}

static int cmd_inject_impl(int32_t hint_pid, int allow_legacy)
{
	size_t cap = 4U * 1024U * 1024U;
	size_t max_cap = 16U * 1024U * 1024U;
	uint8_t *buf;
	size_t len = 0;
	long rc, err = 0;
	int fd, resident = 0;

	(void)hint_pid;

	buf = (uint8_t *)sys6(__NR_mmap, 0, (long)cap, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	if ((unsigned long)buf >= (unsigned long)-4095UL) {
		write_str("STATUS=ERR\nERROR=MMAP_FAILED\n");
		return 1;
	}

	for (;;) {
		long r;
		if (len == cap) {
			size_t new_cap = cap * 2U;
			uint8_t *nbuf;
			if (new_cap > max_cap) {
				mem_zero(buf, len);
				sys2(__NR_munmap, (long)buf, (long)cap);
				write_str("STATUS=ERR\nERROR=PAYLOAD_TOO_LARGE\n");
				return 1;
			}
			nbuf = (uint8_t *)sys6(__NR_mmap, 0, (long)new_cap, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
			if ((unsigned long)nbuf >= (unsigned long)-4095UL) {
				mem_zero(buf, len);
				sys2(__NR_munmap, (long)buf, (long)cap);
				write_str("STATUS=ERR\nERROR=MMAP_GROW_FAILED\n");
				return 1;
			}
			mem_copy(nbuf, buf, len);
			mem_zero(buf, len);
			sys2(__NR_munmap, (long)buf, (long)cap);
			buf = nbuf;
			cap = new_cap;
		}
		r = sys3(__NR_read, 0, (long)(buf + len), (long)(cap - len));
		if (r <= 0)
			break;
		len += (size_t)r;
	}

	if (len < 64) {
		mem_zero(buf, len);
		sys2(__NR_munmap, (long)buf, (long)cap);
		write_str("STATUS=ERR\nERROR=EMPTY_PAYLOAD\n");
		return 1;
	}

	rc = sys3(__NR_init_module, (long)buf, (long)len, (long)"");
	mem_zero(buf, len);
	sys2(__NR_munmap, (long)buf, (long)cap);

	if (rc != 0) {
		long e = -rc;
		if (e == 17) {
			resident = 1;
		} else {
			write_str("STATUS=ERR\nERRNO=");
			write_i64_dec(e);
			write_str("\nERROR=");
			if (e == 8)
				write_str("EXEC_FORMAT_ERROR\n");
			else if (e == 126)
				write_str("KEY_REJECTED\n");
			else if (e == 1 || e == 13)
				write_str("PERMISSION_DENIED\n");
			else if (e == 2)
				write_str("SYMBOL_NOT_FOUND\n");
			else
				write_str("INIT_MODULE_FAILED\n");
			return 1;
		}
	}

	fd = paradise_open_fd(&err);
	if (fd < 0) {
		if (allow_legacy) {
			write_str("STATUS=INIT_OK\nSTEALTH=0\nMODE=LEGACY\nRESIDENT=");
			write_str(resident ? "1\n" : "0\n");
			return 0;
		}
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec(err);
		write_str("\nERROR=PARADISE_HANDSHAKE_FAILED\n");
		return 1;
	}

	sys1(__NR_close, fd);
	write_str("STATUS=OK\nSTEALTH=1\nMODE=PARADISE\nRESIDENT=");
	write_str(resident ? "1\n" : "0\n");
	return 0;
}

static int cmd_inject(int32_t hint_pid)
{
	return cmd_inject_impl(hint_pid, 0);
}

static int cmd_inject_any(int32_t hint_pid)
{
	return cmd_inject_impl(hint_pid, 1);
}

static int cmd_probe(int32_t hint_pid)
{
	long err = 0;
	uint64_t base = 0;
	int32_t mod_pid;
	int fd = paradise_open_fd(&err);

	if (fd < 0) {
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec(err);
		write_str("\nERROR=PARADISE_INACTIVE\n");
		return 1;
	}

	mod_pid = resolve_libc_target_pid(fd, hint_pid);
	if (mod_pid <= 0 || paradise_get_mod_base(fd, mod_pid, "libc.so", &base, &err) != 0) {
		sys1(__NR_close, fd);
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec(err);
		write_str("\nERROR=PARADISE_IOCTL_FAILED\n");
		return 1;
	}

	sys1(__NR_close, fd);
	write_str("STATUS=OK\nSTEALTH=1\nMODE=PARADISE\nBASE=");
	write_u64_hex(base);
	write_str("\n");
	return 0;
}

static int legacy_get_mod_base(int fd, int32_t pid, const char *mod_name, uint64_t *base_out)
{
	struct legacy_mod_base req;
	char name_buf[64];
	size_t i = 0;
	long rc;

	mem_zero(&req, sizeof(req));
	mem_zero(name_buf, sizeof(name_buf));
	while (mod_name && mod_name[i] && i < sizeof(name_buf) - 1) {
		name_buf[i] = mod_name[i];
		i++;
	}
	req.pid = pid;
	req.name = (uint64_t)(uintptr_t)name_buf;
	rc = sys3(__NR_ioctl, fd, (long)LEGACY_IOCTL_MOD_BASE, (long)&req);
	if (rc != 0 || req.base == 0)
		return (rc < 0) ? (int)(-rc) : 22;
	*base_out = req.base;
	return 0;
}

static int cmd_probe_dev(const char *dev_path, int32_t hint_pid)
{
	int32_t target_pid = (hint_pid > 0) ? hint_pid : (int32_t)sys0(__NR_getpid);
	uint64_t base = 0;
	long fd;
	int err;

	if (!dev_path || !dev_path[0]) {
		write_str("STATUS=ERR\nERROR=BAD_DEV_PATH\n");
		return 1;
	}
	fd = sys4(__NR_openat, AT_FDCWD, (long)dev_path, O_RDWR, 0);
	if (fd < 0) {
		long e = -fd;
		if (e == 16) {
			write_str("STATUS=BUSY\nMODE=LEGACY\n");
			return 0;
		}
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec(e);
		write_str("\nERROR=OPEN_FAILED\n");
		return 1;
	}

	err = legacy_get_mod_base((int)fd, target_pid, "libc.so", &base);
	sys1(__NR_close, fd);
	if (err != 0 || base == 0) {
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec((int64_t)err);
		write_str("\nERROR=LEGACY_IOCTL_FAILED\n");
		return 1;
	}

	write_str("STATUS=OK\nSTEALTH=0\nMODE=LEGACY\nBASE=");
	write_u64_hex(base);
	write_str("\n");
	return 0;
}

static int cmd_selftest(int32_t hint_pid)
{
	int32_t self_pid = (int32_t)sys0(__NR_getpid);
	int32_t mod_pid;
	uint64_t base = 0, paddr = 0;
	uint8_t elf_hdr[16];
	volatile uint64_t canary = 0x1122334455667788ULL;
	uint64_t new_val = 0xdeadbeefcafebabeULL;
	uint64_t readback = 0;
	long err = 0;
	int fd, i;

	fd = paradise_open_fd(&err);
	if (fd < 0) {
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec(err);
		write_str("\nERROR=PARADISE_INACTIVE\n");
		return 1;
	}

	mod_pid = resolve_libc_target_pid(fd, hint_pid);
	if (mod_pid <= 0 || paradise_get_mod_base(fd, mod_pid, "libc.so", &base, &err) != 0) {
		sys1(__NR_close, fd);
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec(err);
		write_str("\nERROR=PARADISE_MODBASE_FAILED\n");
		return 1;
	}
	write_str("BASE=");
	write_u64_hex(base);
	write_str("\n");

	mem_zero(elf_hdr, sizeof(elf_hdr));
	if (paradise_read_mem(fd, mod_pid, base, elf_hdr, sizeof(elf_hdr), &paddr, &err) != 0) {
		sys1(__NR_close, fd);
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec(err);
		write_str("\nERROR=READ_MEM_FAILED\n");
		return 1;
	}
	write_str("PADDR=");
	write_u64_hex(paddr);
	write_str("\nELF=");
	for (i = 0; i < 16; i++) {
		if (i > 0)
			write_str(" ");
		write_byte_hex(elf_hdr[i]);
	}
	write_str("\n");
	if (elf_hdr[0] != 0x7f || elf_hdr[1] != 'E' || elf_hdr[2] != 'L' || elf_hdr[3] != 'F') {
		sys1(__NR_close, fd);
		write_str("STATUS=ERR\nERROR=ELF_MAGIC_MISMATCH\n");
		return 1;
	}

	if (paradise_write_mem(fd, self_pid, (uint64_t)(uintptr_t)&canary, &new_val, sizeof(new_val), NULL, &err) != 0) {
		sys1(__NR_close, fd);
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec(err);
		write_str("\nERROR=WRITE_MEM_FAILED\n");
		return 1;
	}
	if (paradise_read_mem(fd, self_pid, (uint64_t)(uintptr_t)&canary, &readback, sizeof(readback), NULL, &err) != 0 ||
	    readback != new_val || canary != new_val) {
		sys1(__NR_close, fd);
		write_str("STATUS=ERR\nERROR=WRITE_VERIFY_MISMATCH\n");
		return 1;
	}
	sys1(__NR_close, fd);
	write_str("WRITE_OK=");
	write_u64_hex(readback);
	write_str("\nSTATUS=OK\nSTEALTH=1\nMODE=PARADISE\n");
	return 0;
}

static int cmd_selftest_dev(const char *dev_path, int32_t hint_pid)
{
	int32_t self_pid = (int32_t)sys0(__NR_getpid);
	int32_t mod_pid = (hint_pid > 0) ? hint_pid : self_pid;
	uint64_t base = 0;
	uint8_t elf_hdr[16];
	volatile uint64_t canary = 0x1122334455667788ULL;
	uint64_t new_val = 0xdeadbeefcafebabeULL;
	uint64_t readback = 0;
	struct legacy_copy_mem cm;
	long fd;
	int err, i;

	if (!dev_path || !dev_path[0]) {
		write_str("STATUS=ERR\nERROR=BAD_DEV_PATH\n");
		return 1;
	}
	fd = sys4(__NR_openat, AT_FDCWD, (long)dev_path, O_RDWR, 0);
	if (fd < 0) {
		long e = -fd;
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec(e);
		write_str("\nERROR=");
		write_str((e == 16) ? "DEVICE_BUSY\n" : "OPEN_FAILED\n");
		return 1;
	}

	err = legacy_get_mod_base((int)fd, mod_pid, "libc.so", &base);
	if (err != 0 || base == 0) {
		sys1(__NR_close, fd);
		write_str("STATUS=ERR\nERRNO=");
		write_i64_dec((int64_t)err);
		write_str("\nERROR=LEGACY_MODBASE_FAILED\n");
		return 1;
	}
	write_str("BASE=");
	write_u64_hex(base);
	write_str("\n");

	mem_zero(elf_hdr, sizeof(elf_hdr));
	mem_zero(&cm, sizeof(cm));
	cm.pid = mod_pid;
	cm.addr = base;
	cm.buffer = (uint64_t)(uintptr_t)elf_hdr;
	cm.size = sizeof(elf_hdr);
	sys3(__NR_ioctl, (int)fd, (long)LEGACY_IOCTL_READ_MEM, (long)&cm);

	write_str("ELF=");
	for (i = 0; i < 16; i++) {
		if (i > 0)
			write_str(" ");
		write_byte_hex(elf_hdr[i]);
	}
	write_str("\n");
	if (elf_hdr[0] != 0x7f || elf_hdr[1] != 'E' || elf_hdr[2] != 'L' || elf_hdr[3] != 'F') {
		sys1(__NR_close, fd);
		write_str("STATUS=ERR\nERROR=ELF_MAGIC_MISMATCH\n");
		return 1;
	}

	mem_zero(&cm, sizeof(cm));
	cm.pid = self_pid;
	cm.addr = (uint64_t)(uintptr_t)&canary;
	cm.buffer = (uint64_t)(uintptr_t)&new_val;
	cm.size = sizeof(new_val);
	sys3(__NR_ioctl, (int)fd, (long)LEGACY_IOCTL_WRITE_MEM, (long)&cm);

	mem_zero(&cm, sizeof(cm));
	cm.pid = self_pid;
	cm.addr = (uint64_t)(uintptr_t)&canary;
	cm.buffer = (uint64_t)(uintptr_t)&readback;
	cm.size = sizeof(readback);
	sys3(__NR_ioctl, (int)fd, (long)LEGACY_IOCTL_READ_MEM, (long)&cm);
	sys1(__NR_close, fd);

	if (canary != new_val || readback != new_val) {
		write_str("STATUS=ERR\nERROR=WRITE_VERIFY_MISMATCH\n");
		return 1;
	}

	write_str("WRITE_OK=");
	write_u64_hex(readback);
	write_str("\nSTATUS=OK\nSTEALTH=0\nMODE=LEGACY\n");
	return 0;
}

int c_main(int argc, char **argv)
{
	int32_t pid_arg = (argc >= 3) ? parse_int(argv[2]) : 0;

	if (argc < 2) {
		write_str("STATUS=ERR\nERROR=BAD_ARGS\n");
		return 1;
	}
	if (str_eq(argv[1], "inject"))
		return cmd_inject(pid_arg);
	if (str_eq(argv[1], "inject-any"))
		return cmd_inject_any(pid_arg);
	if (str_eq(argv[1], "probe"))
		return cmd_probe(pid_arg);
	if (str_eq(argv[1], "selftest"))
		return cmd_selftest(pid_arg);
	if (str_eq(argv[1], "probe-dev") && argc >= 3) {
		int32_t dev_pid = (argc >= 4) ? parse_int(argv[3]) : 0;
		return cmd_probe_dev(argv[2], dev_pid);
	}
	if (str_eq(argv[1], "selftest-dev") && argc >= 3) {
		int32_t dev_pid = (argc >= 4) ? parse_int(argv[3]) : 0;
		return cmd_selftest_dev(argv[2], dev_pid);
	}
	write_str("STATUS=ERR\nERROR=UNKNOWN_CMD\n");
	return 1;
}

__attribute__((naked)) void _start(void)
{
	__asm__ volatile(
		"ldr x0, [sp]\n\t"
		"add x1, sp, #8\n\t"
		"bl c_main\n\t"
		"mov x8, #94\n\t"
		"svc #0\n\t"
		"b .\n\t"
	);
}
