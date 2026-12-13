#include "screenshot_path.h"

#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace {

struct OwnedFile {
    int fd = -1;
    dev_t dev = 0;
    ino_t ino = 0;
};

int whence_of(SDL_IOWhence whence) {
    if (whence == SDL_IO_SEEK_CUR)
        return SEEK_CUR;
    if (whence == SDL_IO_SEEK_END)
        return SEEK_END;
    return SEEK_SET;
}

Sint64 file_size(void* userdata) {
    auto* file = static_cast<OwnedFile*>(userdata);
    struct stat st;
    if (fstat(file->fd, &st) != 0)
        return -1;
    return st.st_size;
}

Sint64 file_seek(void* userdata, Sint64 offset, SDL_IOWhence whence) {
    auto* file = static_cast<OwnedFile*>(userdata);
    const off_t at = lseek(file->fd, static_cast<off_t>(offset), whence_of(whence));
    if (at < 0)
        return -1;
    return at;
}

size_t file_read(void* /*userdata*/, void* /*ptr*/, size_t /*size*/, SDL_IOStatus* status) {
    if (status != nullptr)
        *status = SDL_IO_STATUS_WRITEONLY;
    return 0;
}

size_t file_write(void* userdata, const void* ptr, size_t size, SDL_IOStatus* status) {
    auto* file = static_cast<OwnedFile*>(userdata);
    const auto* bytes = static_cast<const unsigned char*>(ptr);
    size_t done = 0;
    while (done < size) {
        const ssize_t wrote = write(file->fd, bytes + done, size - done);
        if (wrote < 0) {
            if (errno == EINTR)
                continue;
            if (status != nullptr)
                *status = SDL_IO_STATUS_ERROR;
            return 0;
        }
        if (wrote == 0) {
            if (status != nullptr)
                *status = SDL_IO_STATUS_ERROR;
            return 0;
        }
        done += static_cast<size_t>(wrote);
    }
    return done;
}

bool file_flush(void* userdata, SDL_IOStatus* status) {
    auto* file = static_cast<OwnedFile*>(userdata);
    if (fsync(file->fd) != 0) {
        if (status != nullptr)
            *status = SDL_IO_STATUS_ERROR;
        return false;
    }
    return true;
}

bool file_close(void* userdata) {
    auto* file = static_cast<OwnedFile*>(userdata);
    const int fd = file->fd;
    file->fd = -1;
    return fd < 0 || close(fd) == 0;
}

bool same_file(const std::string& path, dev_t dev, ino_t ino) {
    struct stat st;
    if (lstat(path.c_str(), &st) != 0)
        return false;
    return S_ISREG(st.st_mode) && st.st_dev == dev && st.st_ino == ino;
}

}  // namespace

bool save_png_exclusive(SDL_Surface* surface, const std::string& path, std::string* err) {
    if (surface == nullptr || path.empty() || path.back() == '/') {
        *err = "screenshot path is empty";
        return false;
    }
    const int fd = open(path.c_str(), O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW, 0644);
    if (fd < 0) {
        *err = errno == EEXIST ? "screenshot path already exists" : std::strerror(errno);
        return false;
    }
    OwnedFile owned;
    owned.fd = fd;
    struct stat st;
    if (fstat(fd, &st) != 0) {
        *err = std::strerror(errno);
        close(fd);
        unlink(path.c_str());
        return false;
    }
    owned.dev = st.st_dev;
    owned.ino = st.st_ino;

    SDL_IOStreamInterface iface;
    SDL_INIT_INTERFACE(&iface);
    iface.size = file_size;
    iface.seek = file_seek;
    iface.read = file_read;
    iface.write = file_write;
    iface.flush = file_flush;
    iface.close = file_close;
    SDL_IOStream* stream = SDL_OpenIO(&iface, &owned);
    if (stream == nullptr) {
        *err = SDL_GetError();
        close(fd);
        if (same_file(path, owned.dev, owned.ino))
            unlink(path.c_str());
        return false;
    }
    const bool saved = SDL_SavePNG_IO(surface, stream, true);
    if (!saved && err->empty())
        *err = SDL_GetError();
    const bool still_ours = same_file(path, owned.dev, owned.ino);
    if (!saved) {
        if (still_ours)
            unlink(path.c_str());
        else
            *err = "screenshot path changed during write";
        return false;
    }
    if (!still_ours) {
        *err = "screenshot path changed during write";
        return false;
    }
    return true;
}
