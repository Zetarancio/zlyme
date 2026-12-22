#include "music_panel.h"

#include "present.h"

#include <dirent.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <cerrno>

#include <cstdlib>
#include <cstring>
#include <fstream>
#include <sstream>

namespace zlyme {
namespace {

bool audio_name(const char* name) {
    const char* dot = std::strrchr(name, '.');
    if (dot == nullptr)
        return false;
    return std::strcmp(dot, ".mp3") == 0 || std::strcmp(dot, ".ogg") == 0 || std::strcmp(dot, ".flac") == 0 ||
           std::strcmp(dot, ".wav") == 0 || std::strcmp(dot, ".opus") == 0 || std::strcmp(dot, ".m4a") == 0;
}

std::string helper_bin() {
    const char* root = std::getenv("ZLYME_UI_TOOL_ROOT");
    if (root != nullptr && root[0] != '\0')
        return std::string(root) + "/zlyme-music";
    return "/usr/lib/zlyme/music-player/zlyme-music";
}

std::string control_dir() {
    const char* env = std::getenv("ZLYME_UI_MUSIC_CONTROL");
    if (env != nullptr && env[0] != '\0')
        return env;
    return "/tmp/zlyme-music";
}

std::string read_key(const std::string& text, const char* key) {
    const std::string prefix = std::string(key) + "=";
    std::istringstream in(text);
    std::string line;
    while (std::getline(in, line)) {
        if (line.rfind(prefix, 0) == 0)
            return line.substr(prefix.size());
    }
    return {};
}

}  // namespace

MusicPanel::~MusicPanel() { stop(); }

void MusicPanel::enter() {
    stop();
    ++visit_;
    active_ = true;
    wants_player_ = false;
    helper_ok_ = false;
    helper_starting_ = false;
    row_ = 0;
    playing_row_ = 0;
    tracks_.clear();
    title_.clear();
    artist_.clear();
    state_ = "stopped";
    position_ = 0;
    duration_ = 0;
    const char* root = std::getenv("ZLYME_UI_MUSIC_ROOT");
    root_ = root && root[0] ? root : "/storage/Music";
    DIR* d = opendir(root_.c_str());
    if (d == nullptr) {
        message_ = "Music library is unavailable";
        return;
    }
    while (const dirent* ent = readdir(d)) {
        if (ent->d_name[0] == '.' || !audio_name(ent->d_name))
            continue;
        tracks_.push_back(ent->d_name);
        if (tracks_.size() >= 64)
            break;
    }
    closedir(d);
    message_ = tracks_.empty() ? "No music files in this library" : "";
    start_helper();
}

void MusicPanel::leave() {
    active_ = false;
    stop_helper();
}

void MusicPanel::stop() {
    leave();
    if (thread_.joinable())
        thread_.join();
    job_.reset();
}

void MusicPanel::start_helper() {
    const std::string bin = helper_bin();
    unlink((control_dir() + "/status").c_str());
    if (access(bin.c_str(), X_OK) != 0) {
        helper_ok_ = false;
        if (message_.empty())
            message_ = "Playback helper is unavailable";
        return;
    }
    const std::string dir = control_dir();
    mkdir(dir.c_str(), 0700);
    const pid_t pid = fork();
    if (pid == 0) {
        execl(bin.c_str(), bin.c_str(), "--serve", dir.c_str(), static_cast<char*>(nullptr));
        _exit(127);
    }
    helper_pid_ = pid > 0 ? static_cast<int>(pid) : -1;
    helper_ok_ = false;
    helper_starting_ = helper_pid_ > 0;
    if (!helper_starting_ && message_.empty())
        message_ = "Playback helper is unavailable";
}

void MusicPanel::stop_helper() {
    if (helper_pid_ > 0) {
        send("quit");
        kill(helper_pid_, SIGTERM);
        if (waitpid(helper_pid_, nullptr, WNOHANG) == 0) {
            kill(helper_pid_, SIGKILL);
            waitpid(helper_pid_, nullptr, 0);
        }
        helper_pid_ = -1;
    }
    unlink((control_dir() + "/status").c_str());
    helper_ok_ = false;
    helper_starting_ = false;
}

void MusicPanel::send(const std::string& command) {
    const std::string dir = control_dir();
    const std::string path = dir + "/cmd";
    for (int i = 0; i < 40 && access(path.c_str(), F_OK) == 0; ++i)
        usleep(25000);
    const std::string tmp = dir + "/cmd.tmp";
    const int fd = open(tmp.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0)
        return;
    const std::string line = command + "\n";
    if (write(fd, line.data(), line.size()) < 0) {
        close(fd);
        unlink(tmp.c_str());
        return;
    }
    close(fd);
    rename(tmp.c_str(), path.c_str());
}

bool MusicPanel::pump(const std::function<void()>& wake) {
    if (!active_ && !thread_.joinable())
        return false;
    bool changed = false;
    if (helper_starting_ && helper_pid_ > 0) {
        if (access((control_dir() + "/status").c_str(), R_OK) == 0) {
            helper_ok_ = true;
            helper_starting_ = false;
            changed = true;
        } else if (waitpid(helper_pid_, nullptr, WNOHANG) == helper_pid_) {
            helper_pid_ = -1;
            helper_starting_ = false;
            message_ = "Playback helper is unavailable";
            changed = true;
        }
    }
    if (job_ && job_->done.load() && thread_.joinable()) {
        thread_.join();
        if (active_ && job_->visit == visit_ && job_->ok) {
            if (state_ != job_->state || title_ != job_->title || artist_ != job_->artist ||
                duration_ != job_->duration)
                changed = true;
            else if (position_ != job_->position && job_->position / 1000 != position_ / 1000)
                changed = true;
            state_ = job_->state;
            title_ = job_->title;
            artist_ = job_->artist;
            position_ = job_->position;
            duration_ = job_->duration;
        }
        job_.reset();
    }
    if (active_ && helper_ok_ && !thread_.joinable()) {
        auto job = std::make_shared<Job>();
        job->visit = visit_;
        job_ = job;
        thread_ = std::thread([job, wake] {
            std::ifstream in(control_dir() + "/status");
            std::ostringstream out;
            out << in.rdbuf();
            const std::string text = out.str();
            job->ok = !text.empty();
            job->state = read_key(text, "state");
            job->title = read_key(text, "title");
            job->artist = read_key(text, "artist");
            job->file = read_key(text, "file");
            job->position = std::atoi(read_key(text, "position").c_str());
            job->duration = std::atoi(read_key(text, "duration").c_str());
            job->done.store(true);
            wake();
        });
    }
    return changed;
}

bool MusicPanel::input(Action action, const std::function<void()>& wake) {
    (void)wake;
    if (!active_)
        return false;
    if (action == Action::Back) {
        leave();
        return true;
    }
    if (action == Action::Menu)
        return false;
    const int extra = 5;
    if ((action == Action::Up || action == Action::Down) && !tracks_.empty()) {
        const int count = static_cast<int>(tracks_.size()) + extra;
        row_ = (row_ + (action == Action::Down ? 1 : count - 1)) % count;
        return true;
    }
    if (action == Action::Confirm) {
        if (helper_starting_)
            return true;
        if (!helper_ok_) {
            wants_player_ = true;
            return true;
        }
        if (row_ >= 0 && static_cast<std::size_t>(row_) < tracks_.size()) {
            playing_row_ = row_;
            send("play " + root_ + "/" + tracks_[static_cast<std::size_t>(row_)]);
            return true;
        }
        const int base = static_cast<int>(tracks_.size());
        if (row_ == base)
            send(state_ == "playing" ? "pause" : "resume");
        else if (row_ == base + 1)
            send("stop");
        else if (row_ == base + 2 && !tracks_.empty()) {
            playing_row_ = playing_row_ > 0 ? playing_row_ - 1 : 0;
            send("play " + root_ + "/" + tracks_[static_cast<std::size_t>(playing_row_)]);
        } else if (row_ == base + 3 && !tracks_.empty()) {
            playing_row_ = playing_row_ + 1 < base ? playing_row_ + 1 : 0;
            send("play " + root_ + "/" + tracks_[static_cast<std::size_t>(playing_row_)]);
        }
        else
            wants_player_ = true;
        return true;
    }
    return action == Action::Left || action == Action::Right;
}

std::string MusicPanel::markup() const {
    std::vector<PresentItem> rows;
    PresentItem now;
    now.title = title_.empty() ? "Now playing" : title_;
    now.detail = artist_.empty() ? state_ : artist_ + " · " + state_;
    now.role = PresentRole::Status;
    rows.push_back(now);
    PresentItem pos;
    pos.title = "Position";
    pos.detail = std::to_string(position_) + " / " + std::to_string(duration_);
    pos.role = PresentRole::Status;
    rows.push_back(pos);
    for (int i = 0; i < static_cast<int>(tracks_.size()); ++i) {
        PresentItem item;
        item.title = "Track";
        item.detail = tracks_[static_cast<std::size_t>(i)];
        item.role = PresentRole::Status;
        item.selected = i == row_;
        rows.push_back(item);
    }
    const char* actions[] = {"Play or pause", "Stop", "Previous", "Next", "Standalone player"};
    for (int i = 0; i < 5; ++i) {
        PresentItem item;
        item.title = actions[i];
        item.detail = i == 4 ? "Open the existing Music Player" : "";
        item.role = PresentRole::Option;
        item.selected = row_ == static_cast<int>(tracks_.size()) + i;
        rows.push_back(item);
    }
    if (!helper_ok_ && tracks_.empty()) {
        PresentItem item;
        item.title = "Music";
        item.detail = message_.empty() ? "Unavailable" : message_;
        item.unavailable = true;
        rows.push_back(item);
    }
    return present_value_list(rows, message_.empty()
                                        ? "Playback stays on this page. Leaving stops the helper. Volume stays in Quick Menu."
                                        : message_);
}

#ifdef ZLYME_UI_HOST_TEST
std::string MusicPanel::host_state() const {
    if (tracks_.empty())
        return "empty";
    if (state_ == "playing")
        return "playing";
    if (state_ == "paused")
        return "paused";
    return "library";
}
#endif

}  // namespace zlyme
