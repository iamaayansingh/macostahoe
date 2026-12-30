// Lightweight PipeWire raw video frame streamer for MacTahoe 4K GPU Screen Recorder.
#include <pipewire/pipewire.h>
#include <spa/param/video/format-utils.h>
#include <spa/debug/types.h>

#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <sys/mman.h>
#include <unistd.h>

namespace {
struct GrabState {
    pw_main_loop *loop = nullptr;
    pw_context *context = nullptr;
    pw_core *core = nullptr;
    pw_stream *stream = nullptr;
    spa_video_info_raw format{};
    bool format_ready = false;
    bool announced = false;
    volatile sig_atomic_t *stop_flag = nullptr;
};

volatile sig_atomic_t g_stop = 0;

void handle_sig(int) {
    g_stop = 1;
}

void write_all(int fd, const void *buf, size_t len) {
    const uint8_t *p = static_cast<const uint8_t *>(buf);
    while (len > 0 && !g_stop) {
        ssize_t n = ::write(fd, p, len);
        if (n <= 0) {
            if (errno == EINTR) continue;
            g_stop = 1;
            break;
        }
        p += n;
        len -= static_cast<size_t>(n);
    }
}

void on_state_changed(void *userdata, enum pw_stream_state old, enum pw_stream_state state, const char *error) {
    auto *st = static_cast<GrabState *>(userdata);
    if (error && *error) {
        std::fprintf(stderr, "PW_ERROR: %s\n", error);
        std::fflush(stderr);
    }
    if (state == PW_STREAM_STATE_ERROR ||
        (old != PW_STREAM_STATE_UNCONNECTED && state == PW_STREAM_STATE_UNCONNECTED) ||
        g_stop) {
        if (st->loop) pw_main_loop_quit(st->loop);
    }
}

void on_param_changed(void *userdata, uint32_t id, const struct spa_pod *param) {
    auto *st = static_cast<GrabState *>(userdata);
    if (!param || id != SPA_PARAM_Format) return;
    if (spa_format_video_raw_parse(param, &st->format) < 0) return;
    st->format_ready = (st->format.size.width > 0 && st->format.size.height > 0);
    if (st->format_ready && !st->announced) {
        st->announced = true;
        std::fprintf(stderr, "READY %u %u %u\n",
                     st->format.size.width, st->format.size.height,
                     static_cast<unsigned>(st->format.format));
        std::fflush(stderr);
    }
    uint8_t buf[1024];
    struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof(buf));
    const struct spa_pod *params[1];
    params[0] = static_cast<const struct spa_pod *>(spa_pod_builder_add_object(
        &b,
        SPA_TYPE_OBJECT_ParamBuffers, SPA_PARAM_Buffers,
        SPA_PARAM_BUFFERS_dataType, SPA_POD_CHOICE_FLAGS_Int((1 << SPA_DATA_MemFd) | (1 << SPA_DATA_MemPtr))));
    pw_stream_update_params(st->stream, params, 1);
}

void on_process(void *userdata) {
    auto *st = static_cast<GrabState *>(userdata);
    if (g_stop) {
        if (st->loop) pw_main_loop_quit(st->loop);
        return;
    }
    struct pw_buffer *b = pw_stream_dequeue_buffer(st->stream);
    if (!b) return;
    if (st->format_ready && b->buffer && b->buffer->n_datas > 0) {
        struct spa_data *d = &b->buffer->datas[0];
        if (d->data && d->chunk && d->chunk->size > 0) {
            const uint32_t w = st->format.size.width;
            const uint32_t h = st->format.size.height;
            const uint32_t row_bytes = w * 4;
            const uint32_t stride = d->chunk->stride > 0 ? static_cast<uint32_t>(d->chunk->stride) : row_bytes;
            const uint8_t *src = static_cast<const uint8_t *>(d->data) + d->chunk->offset;
            if (stride == row_bytes && d->chunk->size >= static_cast<uint64_t>(row_bytes) * h) {
                write_all(STDOUT_FILENO, src, static_cast<size_t>(row_bytes) * h);
            } else {
                for (uint32_t y = 0; y < h && !g_stop; ++y) {
                    write_all(STDOUT_FILENO, src + static_cast<size_t>(y) * stride, row_bytes);
                }
            }
        }
    }
    pw_stream_queue_buffer(st->stream, b);
    if (g_stop && st->loop) pw_main_loop_quit(st->loop);
}

const struct pw_stream_events kStreamEvents = {
    PW_VERSION_STREAM_EVENTS,
    nullptr, // destroy
    on_state_changed,
    nullptr, // control_info
    nullptr, // io_changed
    on_param_changed,
    nullptr, // add_buffer
    nullptr, // remove_buffer
    on_process,
    nullptr, // drained
    nullptr, // command
    nullptr, // trigger_done
};
} // namespace

int main(int argc, char **argv) {
    if (argc < 3) {
        std::fprintf(stderr, "Usage: %s <pipewire_fd> <node_id>\n", argv[0]);
        return 2;
    }
    std::signal(SIGINT, handle_sig);
    std::signal(SIGTERM, handle_sig);
    std::signal(SIGPIPE, handle_sig);

    int pw_fd = std::atoi(argv[1]);
    uint32_t node_id = static_cast<uint32_t>(std::strtoul(argv[2], nullptr, 10));

    pw_init(&argc, &argv);
    GrabState st;
    st.stop_flag = &g_stop;
    st.loop = pw_main_loop_new(nullptr);
    st.context = pw_context_new(pw_main_loop_get_loop(st.loop), nullptr, 0);
    st.core = pw_context_connect_fd(st.context, fcntl(pw_fd, F_DUPFD_CLOEXEC, 3), nullptr, 0);
    if (!st.core) {
        std::fprintf(stderr, "Failed to connect PipeWire fd\n");
        return 1;
    }

    auto *props = pw_properties_new(
        PW_KEY_MEDIA_TYPE, "Video",
        PW_KEY_MEDIA_CATEGORY, "Capture",
        PW_KEY_MEDIA_ROLE, "Screen",
        nullptr);
    st.stream = pw_stream_new(st.core, "MacTahoe Screen Recorder", props);
    struct spa_hook listener{};
    pw_stream_add_listener(st.stream, &listener, &kStreamEvents, &st);

    uint8_t buf[1024];
    struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof(buf));
    const struct spa_pod *params[1];
    struct spa_rectangle def_size = SPA_RECTANGLE(1920, 1080);
    struct spa_rectangle min_size = SPA_RECTANGLE(1, 1);
    struct spa_rectangle max_size = SPA_RECTANGLE(8192, 8192);
    struct spa_fraction def_fps = SPA_FRACTION(0, 1);
    struct spa_fraction min_fps = SPA_FRACTION(0, 1);
    struct spa_fraction max_fps = SPA_FRACTION(120, 1);

    params[0] = static_cast<const struct spa_pod *>(spa_pod_builder_add_object(
        &b,
        SPA_TYPE_OBJECT_Format, SPA_PARAM_EnumFormat,
        SPA_FORMAT_mediaType, SPA_POD_Id(SPA_MEDIA_TYPE_video),
        SPA_FORMAT_mediaSubtype, SPA_POD_Id(SPA_MEDIA_SUBTYPE_raw),
        SPA_FORMAT_VIDEO_format, SPA_POD_CHOICE_ENUM_Id(3,
            SPA_VIDEO_FORMAT_BGRA,
            SPA_VIDEO_FORMAT_BGRA,
            SPA_VIDEO_FORMAT_BGRx),
        SPA_FORMAT_VIDEO_size, SPA_POD_CHOICE_RANGE_Rectangle(&def_size, &min_size, &max_size),
        SPA_FORMAT_VIDEO_framerate, SPA_POD_CHOICE_RANGE_Fraction(&def_fps, &min_fps, &max_fps)));

    pw_stream_connect(st.stream, PW_DIRECTION_INPUT, node_id,
                      static_cast<pw_stream_flags>(PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS),
                      params, 1);

    pw_main_loop_run(st.loop);

    if (st.stream) pw_stream_destroy(st.stream);
    if (st.core) pw_core_disconnect(st.core);
    if (st.context) pw_context_destroy(st.context);
    if (st.loop) pw_main_loop_destroy(st.loop);
    pw_deinit();
    return 0;
}
