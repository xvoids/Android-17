// Keeps the last 10,000 physical lines from the stock logcat formatter.
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <sqlite3.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifndef LOGCAT
#define LOGCAT "/system/bin/logcat"
#define DATABASE "/data/misc/logd/mng-boot.db"
#define BOOT_ID "/proc/sys/kernel/random/boot_id"
#endif

static sqlite3 *db;
static sqlite3_stmt *insert;
static char boot[64], stamp[32];
static int64_t repeats, skip;

static void sql_error(void) {
    fprintf(stderr, "mng-bootlog: %s\n", sqlite3_errmsg(db));
    exit(1);
}

static void sql(const char *statement) {
    if (sqlite3_exec(db, statement, NULL, NULL, NULL) != SQLITE_OK) sql_error();
}

static sqlite3_stmt *prepare(const char *text) {
    sqlite3_stmt *stmt;
    if (sqlite3_prepare_v2(db, text, -1, &stmt, NULL) != SQLITE_OK) sql_error();
    return stmt;
}

static void open_log(void) {
    FILE *id = fopen(BOOT_ID, "r");
    if (!id || !fgets(boot, sizeof boot, id)) {
        perror("boot ID");
        exit(1);
    }
    fclose(id);
    boot[strcspn(boot, "\r\n")] = 0;
    umask(0077);
    if (sqlite3_open(DATABASE, &db) != SQLITE_OK) sql_error();
    sqlite3_busy_timeout(db, 5000);
    sql("PRAGMA journal_mode=TRUNCATE; PRAGMA synchronous=FULL;"
        "CREATE TABLE IF NOT EXISTS lines("
        "seq INTEGER PRIMARY KEY, boot TEXT NOT NULL, stamp TEXT NOT NULL,"
        "repeats INTEGER NOT NULL, line TEXT NOT NULL);"
        "CREATE TRIGGER IF NOT EXISTS trim_lines AFTER INSERT ON lines "
        "WHEN NEW.seq>10000 BEGIN DELETE FROM lines WHERE seq=NEW.seq-10000; END;");
    sqlite3_stmt *last = prepare("SELECT stamp,repeats FROM lines "
                                 "WHERE seq=(SELECT max(seq) FROM lines) AND boot=?");
    if (sqlite3_bind_text(last, 1, boot, -1, SQLITE_STATIC) != SQLITE_OK) sql_error();
    int rc = sqlite3_step(last);
    if (rc == SQLITE_ROW) {
        snprintf(stamp, sizeof stamp, "%s", sqlite3_column_text(last, 0));
        repeats = skip = sqlite3_column_int64(last, 1);
    } else if (rc != SQLITE_DONE) sql_error();
    sqlite3_finalize(last);
    insert = prepare("INSERT INTO lines(boot,stamp,repeats,line) VALUES(?,?,?,?)");
    if (sqlite3_bind_text(insert, 1, boot, -1, SQLITE_STATIC) != SQLITE_OK) sql_error();
}

// threadtime + epoch + nsec prefixes each physical message line, even in a stack trace.
static void append_line(char *line, size_t length) {
    const char *start = line;
    const char *end = line + length;
    while (start < end && *start == ' ') ++start;
    const char *p = start;
    while (p < end && isdigit((unsigned char)*p)) ++p;
    if (p == start || p == end || *p++ != '.') return; // logcat buffer dividers
    const char *fraction = p;
    while (p < end && isdigit((unsigned char)*p)) ++p;
    size_t n = (size_t)(p - start);
    if (p - fraction != 9 || n >= sizeof stamp || p == end || *p != ' ') return;
    if (strlen(stamp) != n || memcmp(stamp, start, n)) {
        memcpy(stamp, start, n);
        stamp[n] = 0;
        repeats = skip = 0;
    }
    // logcat -T includes the requested timestamp and multiple lines can share it.
    if (skip > 0) { --skip; return; }
    ++repeats;
    if (sqlite3_bind_text(insert, 2, stamp, -1, SQLITE_TRANSIENT) != SQLITE_OK ||
        sqlite3_bind_int64(insert, 3, repeats) != SQLITE_OK ||
        sqlite3_bind_text(insert, 4, line, (int)length, SQLITE_TRANSIENT) != SQLITE_OK ||
        sqlite3_step(insert) != SQLITE_DONE || sqlite3_reset(insert) != SQLITE_OK) sql_error();
}

static int64_t milliseconds(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts)) { perror("clock_gettime"); exit(1); }
    return (int64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

// Bound both commit latency during quiet periods and transaction size under load.
static int consume(int fd) {
    char buf[64 * 1024];
    size_t used = 0;
    int64_t deadline = 0;
    int lines = 0;
    for (;;) {
        int64_t left = deadline ? deadline - milliseconds() : -1;
        if (deadline && (left <= 0 || lines >= 256)) {
            sql("COMMIT");
            deadline = 0;
            lines = 0;
            left = -1;
        }
        struct pollfd in = { .fd = fd, .events = POLLIN };
        int ready = poll(&in, 1, (int)left);
        if (ready < 0 && errno == EINTR) continue;
        if (ready < 0) { perror("poll"); return 1; }
        if (!ready) continue;
        if (used == sizeof buf) { fprintf(stderr, "logcat line too long\n"); return 1; }
        ssize_t n = read(fd, buf + used, sizeof buf - used);
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) { perror("read"); return 1; }
        if (!n) break;
        used += (size_t)n;
        size_t pos = 0;
        while (pos < used) {
            char *nl = memchr(buf + pos, '\n', used - pos);
            if (!nl) break;
            if (!deadline) { sql("BEGIN IMMEDIATE"); deadline = milliseconds() + 500; }
            append_line(buf + pos, (size_t)(nl - (buf + pos)));
            ++lines;
            pos = (size_t)(nl - buf) + 1;
        }
        memmove(buf, buf + pos, used - pos);
        used -= pos;
    }
    if (deadline) sql("COMMIT");
    return 0;
}

int main(int argc, char **argv) {
    open_log();
    char **args = calloc((size_t)argc + 3, sizeof *args);
    if (!args) { perror("calloc"); return 1; }
    int i = 0;
    args[i++] = LOGCAT;
    if (stamp[0]) { args[i++] = "-T"; args[i++] = stamp; }
    for (int j = 1; j < argc; ++j) args[i++] = argv[j];
    int stream[2];
    if (pipe(stream)) { perror("pipe"); return 1; }
    pid_t child = fork();
    if (child < 0) { perror("fork"); return 1; }
    if (!child) {
        if (dup2(stream[1], STDOUT_FILENO) < 0) _exit(126);
        close(stream[0]);
        close(stream[1]);
        execv(LOGCAT, args);
        _exit(127);
    }
    free(args);
    close(stream[1]);
    int rc = consume(stream[0]);
    close(stream[0]);
    int status;
    if (waitpid(child, &status, 0) != child) return 1;
    sqlite3_finalize(insert);
    sqlite3_close(db);
    return rc || !WIFEXITED(status) || WEXITSTATUS(status);
}
