#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/utsname.h>
#include <sys/stat.h>
#include <unistd.h>

#define PRCTL_SUSFS 0xDEADBEEF
#define __NEW_UTS_LEN 64
#define SUSFS_MAX_LEN_PATHNAME 256

#define CMD_SUSFS_ADD_SUS_PATH 0x55550
#define CMD_SUSFS_SET_UNAME 0x55590
#define CMD_SUSFS_ENABLE_LOG 0x555a0
#define CMD_SUSFS_SHOW_VERSION 0x555e1
#define CMD_SUSFS_SHOW_ENABLED_FEATURES 0x555e2
#define CMD_SUSFS_SHOW_VARIANT 0x555e3

struct st_susfs_sus_path {
	unsigned long target_ino;
	char target_pathname[SUSFS_MAX_LEN_PATHNAME];
};

struct st_susfs_uname {
	char release[__NEW_UTS_LEN+1];
	char version[__NEW_UTS_LEN+1];
};

int main(int argc, char *argv[]) {
    int error = 0;
    long ret = 0;

    printf("[*] 1. Check SusFS Version & Variant\n");
    char version[65] = {0};
    char variant[65] = {0};
    uint64_t features = 0;

    prctl(PRCTL_SUSFS, CMD_SUSFS_SHOW_VERSION, (unsigned long)version, 0, (unsigned long)&error);
    prctl(PRCTL_SUSFS, CMD_SUSFS_SHOW_VARIANT, (unsigned long)variant, 0, (unsigned long)&error);
    prctl(PRCTL_SUSFS, CMD_SUSFS_SHOW_ENABLED_FEATURES, (unsigned long)&features, 0, (unsigned long)&error);
    printf("    SusFS Version: %s | Variant: %s | Features: 0x%llx\n", version, variant, (unsigned long long)features);

    printf("[*] 2. Enable kernel logging\n");
    prctl(PRCTL_SUSFS, CMD_SUSFS_ENABLE_LOG, 1, 0, (unsigned long)&error);
    printf("    Logging enabled, err=%d\n", error);

    printf("[*] 3. Test Uname Spoofing\n");
    struct utsname before, after;
    uname(&before);
    printf("    Before: release='%s', version='%s'\n", before.release, before.version);

    struct st_susfs_uname u;
    memset(&u, 0, sizeof(u));
    strncpy(u.release, "4.9.337-Phenix-Stealth-Verified", __NEW_UTS_LEN);
    strncpy(u.version, "#1 SMP PREEMPT 2026 Stealth", __NEW_UTS_LEN);

    ret = prctl(PRCTL_SUSFS, CMD_SUSFS_SET_UNAME, (unsigned long)&u, 0, (unsigned long)&error);
    printf("    CMD_SUSFS_SET_UNAME ret=%ld, error=%d\n", ret, error);

    uname(&after);
    printf("    After:  release='%s', version='%s'\n", after.release, after.version);

    if (strcmp(after.release, "4.9.337-Phenix-Stealth-Verified") == 0) {
        printf("[+] SUCCESS: Uname spoofing is 100%% active and working in kernel space!\n");
    } else {
        printf("[-] Uname mismatch: '%s'\n", after.release);
    }

    return 0;
}
