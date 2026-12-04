#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

int main(int argc, char **argv) {
    char *end = NULL;
    if (argc < 3) {
        fprintf(stderr, "Usage: run-with-timeout SECONDS COMMAND [ARG...]\n");
        return 2;
    }
    errno = 0;
    long seconds = strtol(argv[1], &end, 10);
    if (errno || *end || end == argv[1] || seconds < 1 || seconds > 3600) {
        fprintf(stderr, "Invalid timeout\n");
        return 2;
    }
    struct timespec start, now, pause = {0, 100000000};
    if (clock_gettime(CLOCK_MONOTONIC, &start) != 0) {
        perror("clock_gettime");
        return 1;
    }
    pid_t pid = fork();
    if (pid < 0) {
        perror("fork");
        return 1;
    }
    if (pid == 0) {
        execvp(argv[2], &argv[2]);
        perror("execvp");
        _exit(127);
    }
    int status;
    for (;;) {
        pid_t result = waitpid(pid, &status, WNOHANG);
        if (result == pid) {
            if (WIFEXITED(status)) return WEXITSTATUS(status);
            if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
            return 1;
        }
        if (result < 0 && errno != EINTR) {
            perror("waitpid");
            return 1;
        }
        if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
            perror("clock_gettime");
            kill(pid, SIGKILL);
            while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
            return 1;
        }
        if (now.tv_sec - start.tv_sec > seconds ||
            (now.tv_sec - start.tv_sec == seconds && now.tv_nsec >= start.tv_nsec)) {
            fprintf(stderr, "Command timed out after %ld seconds\n", seconds);
            kill(pid, SIGKILL);
            while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
            return 124;
        }
        nanosleep(&pause, NULL);
    }
}
