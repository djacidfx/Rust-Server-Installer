/* SPDX-License-Identifier: GPL-3.0-only. Copyright (C) 2023-2026 WildCat Studio. */
/* Test double only. Bind three loopback sockets and record orderly SIGINT exit. */
#include <arpa/inet.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static volatile sig_atomic_t stopping;
static void stop(int signum) { stopping = signum; }

static const char *option(int argc, char **argv, const char *name) {
    for (int i = 1; i + 1 < argc; i++)
        if (!strcmp(argv[i], name)) return argv[i + 1];
    exit(3);
}

int main(int argc, char **argv) {
    signal(SIGINT, stop);
    const char *names[] = {"+server.port", "+rcon.port", "+server.queryport"};
    for (int i = 0; i < 3; i++) {
        int tcp = i == 1;
        int port = atoi(option(argc, argv, names[i]));
        int fd = socket(AF_INET, tcp ? SOCK_STREAM : SOCK_DGRAM, 0);
        struct sockaddr_in addr = {
            .sin_family = AF_INET, .sin_port = htons(port),
            .sin_addr.s_addr = htonl(INADDR_LOOPBACK)
        };
        if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) || (tcp && listen(fd, 1)))
            return 1;
    }
    puts("Server startup complete");
    while (!stopping) {
        puts("Saving complete");
        fflush(stdout);
        sleep(1);
    }
    char path[128];
    snprintf(path, sizeof(path), "server/%s/example.sav", option(argc, argv, "+server.identity"));
    FILE *out = fopen(path, "w");
    if (!out) return 2;
    fputs("saved", out);
    return fclose(out);
}
