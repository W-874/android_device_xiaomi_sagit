#define _GNU_SOURCE
#include <errno.h>
#include <getopt.h>
#include <inttypes.h>
#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>

/*
 * Build with the NDK's aarch64-linux-android24-clang:
 *   aarch64-linux-android24-clang -std=c11 -O2 -Wall -Wextra -pthread \
 *       tools/sagit-memprobe.c -o sagit-memprobe
 *   adb push sagit-memprobe /data/local/tmp/
 *   adb shell 'taskset 0xf0 /data/local/tmp/sagit-memprobe --mode chase \
 *       --size-kib 32768 --reps 50' > chase.csv
 */

enum {
    KIB = 1024,
    MIB = KIB * KIB,
    LINE_BYTES = 64,
    MAX_SIZE_KIB = 32 * KIB,
    MAX_REPS = 200,
    MAX_WORKERS = 8,
    WORKER_STACK_BYTES = 256 * KIB,
    MIN_LOADS = MIB,
    MIN_COPY_BYTES = 128 * MIB,
};

struct node {
    struct node *next;
    unsigned char padding[LINE_BYTES - sizeof(struct node *)];
};

_Static_assert(sizeof(struct node) == LINE_BYTES, "one node per Sagit cache line");

struct contention {
    atomic_uint ready;
    atomic_bool stop;
};

static void usage(FILE *out) {
    fputs("Usage: sagit-memprobe [--mode chase|copy|both] [--size-kib 1..32768]\n"
          "                      [--reps 1..200] [--workers 0..8] [--help]\n"
          "Defaults: both modes; 8, 256 and 32768 KiB; 10 reps; 0 workers.\n"
          "Size is per buffer; copy uses two buffers and reports payload MiB/s.\n"
          "All threads inherit taskset affinity. Start real GPU/UI load separately.\n"
          "For paired runs, use the same single size, mode and rep count per arm.\n",
          out);
}

static unsigned number(const char *value, unsigned min, unsigned max, const char *option) {
    char *end;
    errno = 0;
    unsigned long n = strtoul(value, &end, 10);
    if (*value < '0' || *value > '9' || *end != '\0' || errno != 0 || n < min || n > max) {
        fprintf(stderr, "%s requires an integer from %u to %u\n", option, min, max);
        exit(EXIT_FAILURE);
    }
    return (unsigned)n;
}

static void check_system(bool failed, const char *operation) {
    if (failed) {
        perror(operation);
        exit(EXIT_FAILURE);
    }
}

static void check_pthread(int error, const char *operation) {
    if (error != 0) {
        fprintf(stderr, "%s: %s\n", operation, strerror(error));
        exit(EXIT_FAILURE);
    }
}

static void *compute_worker(void *arg) {
    struct contention *load = arg;
    uint64_t x = UINT64_C(0x96a4387cd2ef8915);
    uint64_t y = UINT64_C(0x7d328a54e96b01f3);

    atomic_fetch_add_explicit(&load->ready, 1, memory_order_relaxed);
    while (!atomic_load_explicit(&load->stop, memory_order_relaxed)) {
        for (unsigned i = 0; i < 4096; ++i) {
            x = x * UINT64_C(6364136223846793005) + (x >> 32);
            y = y * UINT64_C(2862933555777941757) + (y >> 32);
        }
        /* Keep both compute chains live without streaming through memory. */
        __asm__ __volatile__("" : "+r"(x), "+r"(y));
    }
    return NULL;
}

static uint64_t now_ns(void) {
    struct timespec ts;
    check_system(clock_gettime(CLOCK_MONOTONIC_RAW, &ts) != 0, "clock_gettime");
    return (uint64_t)ts.tv_sec * UINT64_C(1000000000) + (uint64_t)ts.tv_nsec;
}

static uint64_t elapsed_ns(uint64_t start) {
    uint64_t end = now_ns();
    if (end <= start) {
        fputs("CLOCK_MONOTONIC_RAW did not advance\n", stderr);
        exit(EXIT_FAILURE);
    }
    return end - start;
}

static void *map_buffer(size_t bytes) {
    void *buffer = mmap(NULL, bytes, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    check_system(buffer == MAP_FAILED, "mmap");
    return buffer;
}

static uint64_t random_word(uint64_t *state) {
    uint64_t x = *state;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    *state = x;
    return x * UINT64_C(2685821657736338717);
}

static const struct node *chase(const struct node *p, size_t loads) {
    /* A KiB contains 16 nodes, so every whole-cycle sample is divisible by 8. */
    for (; loads != 0; loads -= 8) {
        p = p->next->next->next->next->next->next->next->next;
    }
    __asm__ __volatile__("" : : "r"(p) : "memory");
    return p;
}

static void measure_chase(size_t bytes, unsigned reps, unsigned workers) {
    struct node *nodes = map_buffer(bytes);
    const size_t count = bytes / sizeof(*nodes);
    uint64_t seed = UINT64_C(0x90ee8ebbd04414eb);

    /* Insert each new node after a random existing node. This builds one cycle
     * and first-touches pages in ascending order, without a shuffle buffer. */
    nodes[0].next = &nodes[0];
    for (size_t i = 1; i < count; ++i) {
        const size_t slot = random_word(&seed) % i;
        nodes[i].next = nodes[slot].next;
        nodes[slot].next = &nodes[i];
    }

    const size_t loads = ((MIN_LOADS + count - 1) / count) * count;
    const struct node *p = chase(nodes, count);
    for (unsigned rep = 1; rep <= reps; ++rep) {
        const uint64_t start = now_ns();
        p = chase(p, loads);
        const uint64_t ns = elapsed_ns(start);
        if (p != nodes) {
            fputs("pointer chase did not close its cycle\n", stderr);
            exit(EXIT_FAILURE);
        }
        check_system(printf("chase,%zu,%u,%u,%" PRIu64 ",%" PRIu64 ",%zu,,%.6f,\n",
                            bytes, workers, rep, start, ns, loads, (double)ns / loads) < 0,
                     "writing CSV");
        check_system(fflush(stdout) == EOF, "flushing CSV");
    }
    check_system(munmap(nodes, bytes) != 0, "munmap chase buffer");
}

static void copy_passes(void *dst, const void *src, size_t bytes, size_t passes) {
    for (size_t i = 0; i < passes; ++i) {
        memcpy(dst, src, bytes);
        /* The destination is observable after each pass even when it repeats. */
        __asm__ __volatile__("" : : "r"(dst) : "memory");
    }
}

static void measure_copy(size_t bytes, unsigned reps, unsigned workers) {
    uint64_t *src = map_buffer(bytes);
    uint64_t *dst = map_buffer(bytes);
    uint64_t seed = UINT64_C(0xe76abc5881539e4d);
    for (size_t i = 0; i < bytes / sizeof(*src); ++i) {
        src[i] = random_word(&seed);
        dst[i] = ~src[i];
    }
    /* Keep destination prefaulting separate from the warm-up copy. */
    __asm__ __volatile__("" : : "r"(dst) : "memory");
    copy_passes(dst, src, bytes, 1);

    const size_t passes = (MIN_COPY_BYTES + bytes - 1) / bytes;
    const size_t copied = passes * bytes;
    for (unsigned rep = 1; rep <= reps; ++rep) {
        const uint64_t start = now_ns();
        copy_passes(dst, src, bytes, passes);
        const uint64_t ns = elapsed_ns(start);
        const double mib_per_s = (double)copied * 1e9 / ((double)ns * MIB);
        check_system(printf("copy,%zu,%u,%u,%" PRIu64 ",%" PRIu64 ",,%zu,,%.6f\n",
                            2 * bytes, workers, rep, start, ns, copied, mib_per_s) < 0,
                     "writing CSV");
        check_system(fflush(stdout) == EOF, "flushing CSV");
    }
    check_system(munmap(dst, bytes) != 0, "munmap copy destination");
    check_system(munmap(src, bytes) != 0, "munmap copy source");
}

int main(int argc, char **argv) {
    const struct option options[] = {
        {"mode", required_argument, NULL, 'm'},
        {"size-kib", required_argument, NULL, 's'},
        {"reps", required_argument, NULL, 'r'},
        {"workers", required_argument, NULL, 'w'},
        {"help", no_argument, NULL, 'h'},
        {0},
    };
    enum { CHASE, COPY, BOTH } mode = BOTH;
    unsigned size_kib = 0, reps = 10, workers = 0;
    int opt;
    while ((opt = getopt_long(argc, argv, "", options, NULL)) != -1) {
        switch (opt) {
        case 'm':
            if (strcmp(optarg, "chase") == 0) {
                mode = CHASE;
            } else if (strcmp(optarg, "copy") == 0) {
                mode = COPY;
            } else if (strcmp(optarg, "both") == 0) {
                mode = BOTH;
            } else {
                fprintf(stderr, "invalid mode: %s\n", optarg);
                return EXIT_FAILURE;
            }
            break;
        case 's':
            size_kib = number(optarg, 1, MAX_SIZE_KIB, "--size-kib");
            break;
        case 'r':
            reps = number(optarg, 1, MAX_REPS, "--reps");
            break;
        case 'w':
            workers = number(optarg, 0, MAX_WORKERS, "--workers");
            break;
        case 'h':
            usage(stdout);
            return EXIT_SUCCESS;
        default:
            usage(stderr);
            return EXIT_FAILURE;
        }
    }
    if (optind != argc) {
        fprintf(stderr, "unexpected argument: %s\n", argv[optind]);
        return EXIT_FAILURE;
    }

    struct contention load = {.ready = 0, .stop = false};
    pthread_t threads[MAX_WORKERS];
    if (workers != 0) {
        pthread_attr_t attr;
        check_pthread(pthread_attr_init(&attr), "pthread_attr_init");
        check_pthread(pthread_attr_setstacksize(&attr, WORKER_STACK_BYTES),
                      "pthread_attr_setstacksize");
        for (unsigned i = 0; i < workers; ++i) {
            check_pthread(pthread_create(&threads[i], &attr, compute_worker, &load),
                          "pthread_create");
        }
        check_pthread(pthread_attr_destroy(&attr), "pthread_attr_destroy");
        while (atomic_load_explicit(&load.ready, memory_order_relaxed) != workers) {
            sched_yield();
        }
    }

    check_system(puts("mode,working_set_bytes,workers,rep,start_mono_raw_ns,elapsed_ns,"
                      "loads,copied_bytes,ns_per_load,mib_per_s") == EOF,
                 "writing CSV header");
    const unsigned defaults[] = {8, 256, MAX_SIZE_KIB};
    const unsigned *sizes = size_kib != 0 ? &size_kib : defaults;
    const size_t count = size_kib != 0 ? 1 : sizeof(defaults) / sizeof(defaults[0]);
    for (size_t i = 0; i < count; ++i) {
        const size_t bytes = (size_t)sizes[i] * KIB;
        if (mode != COPY) {
            measure_chase(bytes, reps, workers);
        }
        if (mode != CHASE) {
            measure_copy(bytes, reps, workers);
        }
    }

    atomic_store_explicit(&load.stop, true, memory_order_relaxed);
    for (unsigned i = 0; i < workers; ++i) {
        check_pthread(pthread_join(threads[i], NULL), "pthread_join");
    }
    return EXIT_SUCCESS;
}
