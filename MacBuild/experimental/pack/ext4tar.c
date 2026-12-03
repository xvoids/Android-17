#define _DARWIN_C_SOURCE
#include <archive.h>
#include <archive_entry.h>
#include <ext2fs/ext2fs.h>
#include <err.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static ext2_filsys fs;
static struct archive *tar;
static char **first_path;

static void check_fs(errcode_t code, const char *path) {
    if (code) errx(1, "%s: %s", path, error_message(code));
}
static void check_tar(int rc) {
    if (rc != ARCHIVE_OK) errx(1, "%s", archive_error_string(tar));
}
static int add_xattr(char *name, char *value, size_t size, void *entry) {
    archive_entry_xattr_add_entry(entry, name, value, size);
    return 0;
}
static void walk(ext2_ino_t ino, const char *path);
static int visit(ext2_ino_t parent, int kind, struct ext2_dir_entry *de,
                 int offset, int blocksize, char *buf, void *data) {
    (void)parent; (void)offset; (void)blocksize; (void)buf;
    if (kind != DIRENT_OTHER_FILE || !de->inode) return 0;
    int len = ext2fs_dirent_name_len(de);
    if (!len || memchr(de->name, '/', len) || memchr(de->name, 0, len))
        errx(1, "invalid ext4 directory entry");
    char *child;
    if (asprintf(&child, "%s/%.*s", (const char *)data, len, de->name) < 0)
        err(1, "asprintf");
    walk(de->inode, child);
    free(child);
    return 0;
}
static void copy_data(ext2_ino_t ino, const char *path, uint64_t remaining, char *target) {
    ext2_file_t file;
    check_fs(ext2fs_file_open(fs, ino, 0, &file), path);
    char buf[64*1024];
    while (remaining) {
        unsigned count = remaining < sizeof(buf) ? (unsigned)remaining : sizeof(buf);
        unsigned got = 0;
        check_fs(ext2fs_file_read(file, buf, count, &got), path);
        if (!got) errx(1, "premature EOF: %s", path);
        if (target) { memcpy(target, buf, got); target += got; }
        else if (archive_write_data(tar, buf, got) != (la_ssize_t)got) errx(1, "%s: archive write failed", path);
        remaining -= got;
    }
    check_fs(ext2fs_file_close(file), path);
}
static void walk(ext2_ino_t ino, const char *path) {
    struct ext2_inode i;
    if (ino > fs->super->s_inodes_count) errx(1, "invalid inode %u", ino);
    check_fs(ext2fs_read_inode(fs, ino, &i), path);
    struct archive_entry *entry = archive_entry_new();
    if (!entry) err(1, "archive_entry_new");
    archive_entry_set_pathname(entry, path);
    archive_entry_set_mode(entry, i.i_mode);
    archive_entry_set_uid(entry, inode_uid(i));
    archive_entry_set_gid(entry, inode_gid(i));
    archive_entry_set_mtime(entry, i.i_mtime, 0);
    struct ext2_xattr_handle *attrs;
    check_fs(ext2fs_xattrs_open(fs, ino, &attrs), path);
    check_fs(ext2fs_xattrs_read(attrs), path);
    check_fs(ext2fs_xattrs_iterate(attrs, add_xattr, entry), path);
    check_fs(ext2fs_xattrs_close(&attrs), path);
    uint64_t size = 0;
    if (!LINUX_S_ISDIR(i.i_mode) && i.i_links_count > 1 && first_path[ino]) {
        archive_entry_set_hardlink(entry, first_path[ino]);
    } else {
        if (i.i_links_count > 1 && !LINUX_S_ISDIR(i.i_mode)) {
            first_path[ino] = strdup(path);
            if (!first_path[ino]) err(1, "strdup");
        }
        if (LINUX_S_ISREG(i.i_mode)) size = EXT2_I_SIZE(&i);
        if (LINUX_S_ISLNK(i.i_mode)) {
            if (i.i_size > 65536) errx(1, "invalid symlink size");
            char *link = calloc(i.i_size + 1, 1);
            if (!link) err(1, "calloc");
            if (ext2fs_is_fast_symlink(&i)) memcpy(link, i.i_block, i.i_size);
            else copy_data(ino, path, i.i_size, link);
            archive_entry_set_symlink(entry, link);
            free(link);
        }
        if (LINUX_S_ISCHR(i.i_mode) || LINUX_S_ISBLK(i.i_mode)) {
            uint32_t old = i.i_block[0], dev = i.i_block[1];
            archive_entry_set_rdevmajor(entry, old ? (old >> 8) & 255 : (dev >> 8) & 4095);
            archive_entry_set_rdevminor(entry, old ? old & 255 : (dev & 255) | ((dev >> 12) & 0xfff00));
        }
    }
    archive_entry_set_size(entry, size);
    check_tar(archive_write_header(tar, entry));
    if (size) copy_data(ino, path, size, NULL);
    check_tar(archive_write_finish_entry(tar));
    archive_entry_free(entry);
    if (LINUX_S_ISDIR(i.i_mode)) check_fs(ext2fs_dir_iterate2(fs, ino, 0, NULL, visit, (void *)path), path);
}
int main(int argc, char **argv) {
    if (argc != 2) errx(2, "usage: ext4tar RAW_EXT4 > output.tar");
    initialize_ext2_error_table();
    check_fs(ext2fs_open(argv[1], EXT2_FLAG_64BITS, 0, 0, unix_io_manager, &fs), argv[1]);
    first_path = calloc((size_t)fs->super->s_inodes_count + 1, sizeof(*first_path));
    if (!first_path) err(1, "calloc");
    tar = archive_write_new();
    check_tar(archive_write_set_format_pax(tar));
    check_tar(archive_write_set_options(tar, "xattrheader=SCHILY"));
    check_tar(archive_write_open_fd(tar, 1));
    walk(EXT2_ROOT_INO, ".");
    check_tar(archive_write_close(tar));
    archive_write_free(tar);
    check_fs(ext2fs_close(fs), argv[1]);
    return 0;
}
