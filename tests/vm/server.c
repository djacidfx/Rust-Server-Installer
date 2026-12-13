/* Test double only. Bind three loopback sockets and record orderly SIGINT exit. */
#include <arpa/inet.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

static volatile sig_atomic_t stopping;
static void stop(int signum) { stopping = signum; }

int main(void) {
    signal(SIGINT, stop);
    for (int port = 28015; port <= 28017; port++) {
        int tcp = port == 28016;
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
    FILE *out = fopen("server/rustserver/example.sav", "w");
    if (!out) return 2;
    fputs("saved", out);
    return fclose(out);
}
