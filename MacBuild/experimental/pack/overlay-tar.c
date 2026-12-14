#define _DARWIN_C_SOURCE
#include <archive.h>
#include <archive_entry.h>
#include <ctype.h>
#include <err.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static void check(int status, struct archive *a) {
    if (status != ARCHIVE_OK) errx(1, "%s", archive_error_string(a));
}

static void write_data(struct archive *out, const void *buf, size_t size) {
    if (archive_write_data(out, buf, size) != (la_ssize_t)size)
        errx(1, "tar write failed: %s", archive_error_string(out));
}

static void copy_member(struct archive *in, struct archive *out) {
    char buf[65536];
    la_ssize_t count;
    while ((count = archive_read_data(in, buf, sizeof(buf))) > 0)
        write_data(out, buf, (size_t)count);
    if (count < 0) errx(1, "%s", archive_error_string(in));
}

static void replace_member(struct archive *out, struct archive_entry *entry,
                           const char *source_path) {
    FILE *source = fopen(source_path, "rb");
    if (!source) err(1, "%s", source_path);
    struct stat st;
    if (fstat(fileno(source), &st) != 0) err(1, "fstat %s", source_path);
    if (!S_ISREG(st.st_mode) || st.st_size < 0 || st.st_size > 64 * 1024 * 1024 ||
        archive_entry_filetype(entry) != AE_IFREG || archive_entry_hardlink(entry) ||
        archive_entry_symlink(entry))
        errx(1, "invalid replacement entry %s", archive_entry_pathname(entry));

    /* Keep the original root ownership, mode and SELinux xattrs from AOSP. */
    archive_entry_set_size(entry, st.st_size);
    check(archive_write_header(out, entry), out);
    char buf[65536];
    size_t count;
    while ((count = fread(buf, 1, sizeof(buf), source)) > 0)
        write_data(out, buf, count);
    if (ferror(source)) err(1, "read %s", source_path);
    if (fclose(source) != 0) err(1, "close %s", source_path);
    check(archive_write_finish_entry(out), out);
}

static void set_metadata(struct archive_entry *entry, const void *label, size_t label_size,
                         mode_t mode) {
    archive_entry_set_mode(entry, mode);
    archive_entry_set_uid(entry, 0);
    archive_entry_set_gid(entry, 0);
    archive_entry_set_uname(entry, NULL);
    archive_entry_set_gname(entry, NULL);
    archive_entry_xattr_clear(entry);
    archive_entry_xattr_add_entry(entry, "security.selinux", label, label_size);
}

static void copy_label(struct archive_entry *entry, void **label, size_t *size) {
    const char *key;
    const void *value;
    archive_entry_xattr_reset(entry);
    while (archive_entry_xattr_next(entry, &key, &value, size) == ARCHIVE_OK) {
        if (strcmp(key, "security.selinux") == 0) {
            if (!*size) errx(1, "empty SELinux label on %s", archive_entry_pathname(entry));
            *label = malloc(*size);
            if (!*label) err(1, "malloc label");
            memcpy(*label, value, *size);
            return;
        }
    }
    errx(1, "%s lacks a SELinux label", archive_entry_pathname(entry));
}

static void expand_capex(struct archive *in, struct archive *out, struct archive_entry *entry) {
    FILE *temp = tmpfile();
    if (!temp) err(1, "tmpfile");
    check(archive_read_data_into_fd(in, fileno(temp)), in);
    if (fseek(temp, 0, SEEK_SET) != 0) err(1, "rewind capex");

    struct archive *zip = archive_read_new();
    check(archive_read_support_format_zip(zip), zip);
    check(archive_read_open_fd(zip, fileno(temp), 65536), zip);
    struct archive_entry *member;
    int status;
    int found = 0;
    while ((status = archive_read_next_header(zip, &member)) == ARCHIVE_OK) {
        if (strcmp(archive_entry_pathname(member), "original_apex") != 0) continue;
        if (found || archive_entry_filetype(member) != AE_IFREG ||
            !archive_entry_size_is_set(member) || archive_entry_size(member) <= 0)
            errx(1, "invalid original_apex in %s", archive_entry_pathname(entry));

        char *new_path = strdup(archive_entry_pathname(entry));
        if (!new_path) err(1, "strdup");
        strcpy(new_path + strlen(new_path) - 6, ".apex");
        archive_entry_set_pathname(entry, new_path);
        free(new_path);
        void *label;
        size_t label_size;
        copy_label(entry, &label, &label_size);
        set_metadata(entry, label, label_size, AE_IFREG | 0644);
        free(label);
        archive_entry_set_size(entry, archive_entry_size(member));
        check(archive_write_header(out, entry), out);
        copy_member(zip, out);
        check(archive_write_finish_entry(out), out);
        found = 1;
    }
    if (status != ARCHIVE_EOF) check(status, zip);
    if (!found) errx(1, "original_apex missing from %s", archive_entry_pathname(entry));
    archive_read_free(zip);
    if (fclose(temp) != 0) err(1, "close capex");
}

static void patch_text(struct archive *in, struct archive *out, struct archive_entry *entry,
                       int is_ueventd) {
    static const char mali[] = "/dev/mali0 0666 system system";
    static const char property[] = "ro.lockscreen.disable.default=true\n";
    static const char key[] = "ro.lockscreen.disable.default=";
    la_int64_t size = archive_entry_size(entry);
    if (archive_entry_filetype(entry) != AE_IFREG || archive_entry_hardlink(entry) ||
        size < 0 || size > 1024 * 1024)
        errx(1, "invalid text entry %s", archive_entry_pathname(entry));
    char *text = calloc((size_t)size + 1, 1);
    char *result = malloc((size_t)size + sizeof(property) + sizeof(mali) + 2);
    if (!text || !result) err(1, "allocate text buffer");
    size_t read_size = 0;
    while (read_size < (size_t)size) {
        la_ssize_t got = archive_read_data(in, text + read_size, (size_t)size - read_size);
        if (got <= 0) errx(1, "truncated archive text");
        read_size += (size_t)got;
    }
    if (memchr(text, '\0', read_size)) errx(1, "unexpected NUL in %s", archive_entry_pathname(entry));

    size_t used = 0;
    if (is_ueventd) {
        int found = 0;
        for (const char *line = text; *line; ) {
            const char *end = strchr(line, '\n');
            if (!end) end = line + strlen(line);
            size_t length = 0;
            char normalized[sizeof(mali)];
            for (const char *p = line; p < end; p++) {
                if (isspace((unsigned char)*p)) continue;
                if (length && p > line && isspace((unsigned char)p[-1])) {
                    if (length >= sizeof(normalized) - 1) break;
                    normalized[length++] = ' ';
                }
                if (length >= sizeof(normalized) - 1) {
                    length = sizeof(normalized);
                    break;
                }
                normalized[length++] = *p;
            }
            if (length == sizeof(mali) - 1 && memcmp(normalized, mali, length) == 0) found = 1;
            line = *end ? end + 1 : end;
        }
        memcpy(result, text, read_size);
        used = read_size;
        if (!found) used += (size_t)sprintf(result + used, "\n%s\n", mali);
    } else {
        for (const char *line = text; *line; ) {
            const char *end = strchr(line, '\n');
            if (!end) end = line + strlen(line);
            size_t length = (size_t)(end - line);
            if (length < sizeof(key) - 1 || memcmp(line, key, sizeof(key) - 1) != 0) {
                if (length && line[length - 1] == '\r') length--;
                memcpy(result + used, line, length);
                used += length;
                result[used++] = '\n';
            }
            line = *end ? end + 1 : end;
        }
        memcpy(result + used, property, sizeof(property) - 1);
        used += sizeof(property) - 1;
    }
    archive_entry_set_size(entry, (la_int64_t)used);
    check(archive_write_header(out, entry), out);
    write_data(out, result, used);
    check(archive_write_finish_entry(out), out);
    free(result);
    free(text);
}

struct overlay {
    const char *path;
    const char *file;
    int from_radio;
};

static const struct overlay additions[] = {
    {"system/etc/vintf/compatibility_matrix.k518-legacy.xml", "compatibility_matrix.k518-legacy.xml", 0},
    {"system/etc/vintf/manifest/k518-vndk29.xml", "k518-vndk29.xml", 0},
    {"system/etc/k518-wifi", NULL, 0},
    {"system/etc/k518-wifi/rtw88", NULL, 0},
    {"system/etc/k518-wifi/rtw_core.ko", "rtw_core.ko", 1},
    {"system/etc/k518-wifi/rtw_8723d.ko", "rtw_8723d.ko", 1},
    {"system/etc/k518-wifi/rtw_8723x.ko", "rtw_8723x.ko", 1},
    {"system/etc/k518-wifi/rtw_sdio.ko", "rtw_sdio.ko", 1},
    {"system/etc/k518-wifi/rtw_8723ds.ko", "rtw_8723ds.ko", 1},
    {"system/etc/k518-wifi/rtw88/rtw8723d_fw.bin", "rtw88/rtw8723d_fw.bin", 1},
    {"system/etc/init/k518-wifi.rc", "k518-wifi.rc", 0},
};

static void add_member(struct archive *out, const struct overlay *item, const char *root,
                       const void *label, size_t size) {
    struct archive_entry *entry = archive_entry_new();
    if (!entry) err(1, "archive_entry_new");
    archive_entry_set_pathname(entry, item->path);
    set_metadata(entry, label, size, item->file ? AE_IFREG | 0644 : AE_IFDIR | 0755);
    FILE *source = NULL;
    if (item->file) {
        char *path;
        if (asprintf(&path, "%s/%s", root, item->file) < 0) err(1, "asprintf");
        source = fopen(path, "rb");
        if (!source) err(1, "%s", path);
        free(path);
        struct stat st;
        if (fstat(fileno(source), &st) != 0) err(1, "fstat");
        if (!S_ISREG(st.st_mode)) errx(1, "%s is not a regular file", item->file);
        archive_entry_set_size(entry, st.st_size);
    } else {
        archive_entry_set_size(entry, 0);
    }
    check(archive_write_header(out, entry), out);
    if (source) {
        char buf[65536];
        size_t count;
        while ((count = fread(buf, 1, sizeof(buf), source)) > 0) write_data(out, buf, count);
        if (ferror(source)) err(1, "read overlay");
        if (fclose(source) != 0) err(1, "close overlay");
    }
    check(archive_write_finish_entry(out), out);
    archive_entry_free(entry);
}

struct apex_name {
    char *name;
    struct apex_name *next;
};

static int remember_apex(struct apex_name **names, const char *path) {
    static const char prefix[] = "system/apex/";
    if (strncmp(path, prefix, sizeof(prefix) - 1) != 0) return 0;
    const char *name = path + sizeof(prefix) - 1;
    size_t length = strlen(name);
    if (strchr(name, '/') || length <= 5) return 0;
    int compressed = length > 6 && strcmp(name + length - 6, ".capex") == 0;
    if (!compressed && strcmp(name + length - 5, ".apex") != 0) return 0;
    struct apex_name *item = malloc(sizeof(*item));
    if (!item || !(item->name = strdup(name))) err(1, "record APEX name");
    if (compressed) strcpy(item->name + length - 6, ".apex");
    for (struct apex_name *seen = *names; seen; seen = seen->next) {
        if (strcmp(seen->name, item->name) == 0) errx(1, "duplicate APEX %s", item->name);
    }
    item->next = *names;
    *names = item;
    return compressed;
}

int main(int argc, char **argv) {
    if (argc != 3 && argc != 5 && argc != 7)
        errx(2, "usage: overlay-tar RADIO_DIR SYSTEM_DIR [PLAT_POLICY_CIL PLAT_FILE_CONTEXTS [VNDK29_APEX VINTF_DEVICE_MATRIX]] < base.pax > system.pax");

    struct archive *in = archive_read_new(), *out = archive_write_new();
    check(archive_read_support_format_tar(in), in);
    check(archive_read_open_fd(in, STDIN_FILENO, 65536), in);
    check(archive_write_set_format_pax(out), out);
    check(archive_write_set_options(out, "xattrheader=SCHILY"), out);
    check(archive_write_open_fd(out, STDOUT_FILENO), out);

    struct apex_name *apex_names = NULL;
    void *label = NULL;
    size_t label_size = 0;
    int found_props = 0;
    int found_verifier = 0;
    int found_policy = 0;
    int found_contexts = 0;
    const char *ctx = getenv("K518_MNG_CONTEXTS");
    static const struct { const char *path, *label; } executables[] = {
        {"system/bin/mng-bootlog", "u:object_r:logcat_exec:s0"},
        {"system/system_ext/bin/android17-mng", "u:object_r:android17_mng_exec:s0"},
        {"system/system_ext/bin/qw1-tablet-boot", "u:object_r:qw1_tablet_exec:s0"},
        {"system/system_ext/bin/qw1-tablet-setup", "u:object_r:qw1_tablet_setup_exec:s0"},
        {"system/system_ext/bin/qw1-uart-cutover", "u:object_r:android17_mng_bridge_guardian_exec:s0"},
        {"system/system_ext/bin/qw1-uart-guardian", "u:object_r:android17_mng_bridge_guardian_exec:s0"},
    };
    static const char *const rules[] = {
        "system/etc/selinux/plat_property_contexts",
        "system/etc/selinux/plat_sepolicy_and_mapping.sha256",
        "system/etc/selinux/plat_seapp_contexts",
        "system/etc/selinux/plat_mac_permissions.xml",
        "system/etc/selinux/mapping/29.0.cil"
    };
    unsigned seen_exec = 0, seen_rule = 0;
    int found_vndk29 = 0;
    int found_matrix = 0;
    struct archive_entry *entry;
    int status;
    while ((status = archive_read_next_header(in, &entry)) == ARCHIVE_OK) {
        const char *path = archive_entry_pathname(entry);
        if (strncmp(path, "./", 2) == 0) path += 2;
        size_t length = strlen(path);
        if (length && path[length - 1] == '/') length--;
        for (size_t i = 0; i < sizeof(additions) / sizeof(*additions); i++) {
            if (strlen(additions[i].path) == length && strncmp(path, additions[i].path, length) == 0)
                errx(1, "duplicate overlay path %s", path);
        }
        if (strcmp(path, "system/system_ext/framework/qw1-setup-verifier.jar") == 0) {
            if (found_verifier++ || archive_entry_filetype(entry) != AE_IFREG ||
                archive_entry_hardlink(entry) || archive_entry_symlink(entry))
                errx(1, "invalid verifier entry %s", path);
            /* tabletSetup requires a root-owned regular file with mode 0444. */
            archive_entry_set_perm(entry, 0444);
            archive_entry_set_uid(entry, 0);
            archive_entry_set_gid(entry, 0);
            archive_entry_set_uname(entry, NULL);
            archive_entry_set_gname(entry, NULL);
        }
        if (ctx) {
            static const struct { const char *path, *label; } policy_labels[] = {
                {"system/etc/selinux/plat_file_contexts", "u:object_r:file_contexts_file:s0"},
                {"system/etc/selinux/plat_mac_permissions.xml", "u:object_r:mac_perms_file:s0"},
                {"system/etc/selinux/plat_property_contexts", "u:object_r:property_contexts_file:s0"},
                {"system/etc/selinux/plat_seapp_contexts", "u:object_r:seapp_contexts_file:s0"},
                {"system/etc/selinux/mapping/29.0.cil", "u:object_r:sepolicy_file:s0"}
            };
            if ((!*path || !strcmp(path, ".")) && archive_entry_filetype(entry) == AE_IFDIR)
                set_metadata(entry, "u:object_r:rootfs:s0", sizeof("u:object_r:rootfs:s0"), AE_IFDIR | 0755);
            for (size_t n = 0; n < sizeof(policy_labels)/sizeof(*policy_labels); n++) {
                if (strcmp(path, policy_labels[n].path)) continue;
                if (archive_entry_filetype(entry) != AE_IFREG || archive_entry_hardlink(entry))
                    errx(1, "invalid SELinux input %s", path);
                const char *label = policy_labels[n].label;
                set_metadata(entry, label, strlen(label)+1, AE_IFREG | 0644);
            }
            for (size_t j = 0; j < sizeof(executables)/sizeof(*executables); j++) {
                if (strcmp(path, executables[j].path)) continue;
                if ((seen_exec & (1u << j)) || archive_entry_filetype(entry) != AE_IFREG ||
                    archive_entry_hardlink(entry) || archive_entry_symlink(entry) ||
                    archive_entry_uid(entry) != 0 || !(archive_entry_perm(entry) & 0111))
                    errx(1, "invalid MNG executable %s", path);
                seen_exec |= 1u << j;
                if (!strcmp(path, "system/system_ext/bin/android17-mng") ||
                    !strcmp(path, "system/system_ext/bin/qw1-uart-cutover") ||
                    !strcmp(path, "system/system_ext/bin/qw1-uart-guardian")) {
                    archive_entry_set_perm(entry, 0700);
                    archive_entry_set_gid(entry, 0);
                    archive_entry_set_gname(entry, NULL);
                }
                const char *key;
                const void *value;
                size_t size;
                archive_entry_xattr_reset(entry);
                while (archive_entry_xattr_next(entry, &key, &value, &size) == ARCHIVE_OK)
                    if (strcmp(key, "security.selinux"))
                        errx(1, "unexpected xattr %s on %s", key, path);
                archive_entry_xattr_clear(entry);
                archive_entry_xattr_add_entry(entry, "security.selinux", executables[j].label,
                                              strlen(executables[j].label) + 1);
            }
            int replaced = 0;
            for (size_t j = 0; j < sizeof(rules)/sizeof(*rules); j++) {
                if (strcmp(path, rules[j])) continue;
                if (seen_rule & (1u << j)) errx(1, "duplicate %s", path);
                seen_rule |= 1u << j;
                char *name;
                if (asprintf(&name, "%s/%s", ctx, path + strlen("system/etc/selinux/")) < 0)
                    err(1, "asprintf");
                replace_member(out, entry, name);
                free(name);
                replaced = 1;
            }
            if (replaced) continue;
        }
        int compressed_apex = remember_apex(&apex_names, path);
        if (strcmp(path, "system/etc/ueventd.rc") == 0) {
            if (label) errx(1, "duplicate %s", path);
            copy_label(entry, &label, &label_size);
            patch_text(in, out, entry, 1);
        } else if (strcmp(path, "system/build.prop") == 0) {
            if (found_props) errx(1, "duplicate %s", path);
            found_props = 1;
            patch_text(in, out, entry, 0);
        } else if (argc >= 5 && strcmp(path, "system/etc/selinux/plat_sepolicy.cil") == 0) {
            if (found_policy++) errx(1, "duplicate %s", path);
            replace_member(out, entry, argv[3]);
        } else if (argc >= 5 && strcmp(path, "system/etc/selinux/plat_file_contexts") == 0) {
            if (found_contexts++) errx(1, "duplicate %s", path);
            replace_member(out, entry, argv[4]);
        } else if (argc == 7 && strcmp(path, "system/system_ext/apex/com.android.vndk.v29.apex") == 0) {
            if (found_vndk29++) errx(1, "duplicate %s", path);
            replace_member(out, entry, argv[5]);
        } else if (argc == 7 && strcmp(path, "system/etc/vintf/compatibility_matrix.device.xml") == 0) {
            if (found_matrix++) errx(1, "duplicate %s", path);
            replace_member(out, entry, argv[6]);
        } else if (compressed_apex) {
            if (archive_entry_filetype(entry) != AE_IFREG || archive_entry_hardlink(entry))
                errx(1, "invalid CAPEX entry %s", path);
            expand_capex(in, out, entry);
        } else {
            check(archive_write_header(out, entry), out);
            copy_member(in, out);
            check(archive_write_finish_entry(out), out);
        }
    }
    if (status != ARCHIVE_EOF) check(status, in);
    if (ctx && (argc < 5 || seen_exec != (1u << (sizeof(executables)/sizeof(*executables))) - 1 ||
                seen_rule != (1u << (sizeof(rules)/sizeof(*rules))) - 1))
        errx(1, "missing MNG executable or policy input");
    if (!label || !found_props) errx(1, "missing ueventd.rc or build.prop");
    if (argc >= 5 && (found_policy != 1 || found_contexts != 1))
        errx(1, "expected one existing platform CIL and file-contexts entry to replace");
    if (argc == 7 && (found_vndk29 != 1 || found_matrix != 1))
        errx(1, "missing VNDK 29 APEX or device matrix entry");
    for (size_t i = 0; i < sizeof(additions) / sizeof(*additions); i++)
        add_member(out, &additions[i], additions[i].from_radio ? argv[1] : argv[2], label, label_size);

    while (apex_names) {
        struct apex_name *next = apex_names->next;
        free(apex_names->name);
        free(apex_names);
        apex_names = next;
    }
    free(label);
    check(archive_write_close(out), out);
    archive_write_free(out);
    archive_read_free(in);
    return 0;
}
