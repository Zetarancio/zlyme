#include "music_panel.h"

#include "present.h"

#include <dirent.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <cerrno>

#include <cstdlib>
#include <cstring>
#include <fstream>
#include <mutex>
#include <sstream>

namespace zlyme {
namespace {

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

std::string music_root() {
    const char* root = std::getenv("ZLYME_UI_MUSIC_ROOT");
    return root && root[0] ? root : "/storage/Music";
}

std::string podcast_root() {
    const char* root = std::getenv("ZLYME_UI_PODCAST_ROOT");
    return root && root[0] ? root : "/storage/Podcasts";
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

bool complete_record(const std::string& text) {
    return text.find("\nend\n") != std::string::npos || (text.size() >= 4 && text.compare(text.size() - 4, 4, "end\n") == 0);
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
    podcasts_ = false;
    row_ = 0;
    tracks_.clear();
    folders_.clear();
    title_.clear();
    artist_.clear();
    artwork_.clear();
    state_ = "stopped";
    position_ = 0;
    duration_ = 0;
    root_ = music_root();
    current_ = root_;
    DIR* d = opendir(root_.c_str());
    if (d == nullptr) {
        message_ = "Music library is unavailable";
    } else {
        closedir(d);
        message_.clear();
    }
    session_ = std::to_string(visit_);
    seq_ = 0;
    pending_cmds_.clear();
    start_helper();
}

void MusicPanel::leave() {
    active_ = false;
    artwork_.clear();
    stop_helper();
}

void MusicPanel::stop() {
    leave();
    if (thread_.joinable())
        thread_.join();
    job_.reset();
}

std::string MusicPanel::session_dir() const {
    return control_dir() + "/" + session_;
}

void MusicPanel::start_helper() {
    const std::string bin = helper_bin();
    const std::string dir = session_dir();
    mkdir(control_dir().c_str(), 0700);
    mkdir(dir.c_str(), 0700);
    unlink((dir + "/status").c_str());
    unlink((dir + "/list").c_str());
    unlink((dir + "/cmd").c_str());
    unlink((dir + "/ack").c_str());
    if (access(bin.c_str(), X_OK) != 0) {
        helper_ok_ = false;
        if (message_.empty())
            message_ = "Playback helper is unavailable";
        return;
    }
    const pid_t pid = fork();
    if (pid == 0) {
        prctl(PR_SET_PDEATHSIG, SIGTERM);
        if (getppid() == 1)
            _exit(127);
        execl(bin.c_str(), bin.c_str(), "--serve", dir.c_str(), current_.c_str(), session_.c_str(),
              static_cast<char*>(nullptr));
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
        kill(helper_pid_, SIGTERM);
        bool reaped = false;
        for (int i = 0; i < 20; ++i) {
            const pid_t got = waitpid(helper_pid_, nullptr, WNOHANG);
            if (got == helper_pid_ || (got < 0 && errno == ECHILD)) {
                reaped = true;
                break;
            }
            usleep(25000);
        }
        if (!reaped) {
            kill(helper_pid_, SIGKILL);
            waitpid(helper_pid_, nullptr, 0);
        }
        helper_pid_ = -1;
    }
    const std::string dir = session_dir();
    unlink((dir + "/status").c_str());
    unlink((dir + "/list").c_str());
    unlink((dir + "/cmd").c_str());
    unlink((dir + "/ack").c_str());
    helper_ok_ = false;
    helper_starting_ = false;
}

void MusicPanel::scan_current() {
    send("scan " + current_);
}

void MusicPanel::send(const std::string& command) {
    std::lock_guard<std::mutex> lock(cmd_mu_);
    if (pending_cmds_.size() >= 8) {
        message_ = "Playback command queue is full";
        return;
    }
    pending_cmds_.push_back(command);
}

bool MusicPanel::pump(const std::function<void()>& wake) {
    if (!active_ && !thread_.joinable())
        return false;
    bool changed = false;
    if (helper_starting_ && helper_pid_ > 0) {
        if (access((session_dir() + "/status").c_str(), R_OK) == 0 &&
            access((session_dir() + "/list").c_str(), R_OK) == 0) {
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
        if (active_ && job_->visit == visit_ && !job_->command_result.empty() && job_->command_result != "ok") {
            if (job_->command_result == "unknown")
                message_ = "Playback command outcome is unknown";
            else if (job_->command_result == "rejected")
                message_ = "Playback command was rejected";
            else
                message_ = "Playback command failed";
            artwork_.clear();
            changed = true;
        }
        if (active_ && job_->visit == visit_ && job_->ok) {
            if (state_ != job_->state || title_ != job_->title || artist_ != job_->artist ||
                duration_ != job_->duration)
                changed = true;
            else if (position_ != job_->position && job_->position / 1000 != position_ / 1000)
                changed = true;
            if (tracks_.size() != job_->tracks.size() || folders_ != job_->folders)
                changed = true;
            state_ = job_->state;
            title_ = job_->title;
            artist_ = job_->artist;
            artwork_ = job_->artwork;
            position_ = job_->position;
            duration_ = job_->duration;
            tracks_ = job_->tracks;
            folders_ = job_->folders;
            if (tracks_.empty() && folders_.empty() && message_.empty())
                message_ = podcasts_ ? "No podcast files in this library" : "No music files in this library";
            else if (!tracks_.empty() || !folders_.empty())
                message_.clear();
        }
        job_.reset();
        job_has_command_ = false;
    }
    const auto now = std::chrono::steady_clock::now();
    if (active_ && helper_ok_ && !thread_.joinable() &&
        (status_at_.time_since_epoch().count() == 0 ||
         now - status_at_ >= std::chrono::milliseconds(250))) {
        status_at_ = now;
        auto job = std::make_shared<Job>();
        job->visit = visit_;
        job_ = job;
        std::string command;
        {
            std::lock_guard<std::mutex> lock(cmd_mu_);
            if (!pending_cmds_.empty() && access((session_dir() + "/cmd").c_str(), F_OK) != 0) {
                command = pending_cmds_.front();
                pending_cmds_.erase(pending_cmds_.begin());
            }
        }
        job_has_command_ = !command.empty();
        const std::string current = current_;
        const std::string dir = session_dir();
        const std::string session = session_;
        const unsigned seq = ++seq_;
        thread_ = std::thread([job, current, dir, session, seq, command, wake] {
            std::string deliver = command;
            if (!deliver.empty() && access((dir + "/cmd").c_str(), F_OK) == 0)
                deliver.clear();
            if (!deliver.empty()) {
                const std::string path = dir + "/cmd";
                const std::string tmp = dir + "/cmd.tmp";
                const int fd = open(tmp.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0600);
                const std::string line = "seq=" + std::to_string(seq) + " " + deliver + "\n";
                if (fd < 0 || write(fd, line.data(), line.size()) != static_cast<ssize_t>(line.size())) {
                    if (fd >= 0)
                        close(fd);
                    unlink(tmp.c_str());
                    job->command_result = "failed";
                    job->ok = false;
                    job->done.store(true);
                    wake();
                    return;
                }
                if (close(fd) != 0 || rename(tmp.c_str(), path.c_str()) != 0) {
                    unlink(tmp.c_str());
                    job->command_result = "failed";
                    job->ok = false;
                    job->done.store(true);
                    wake();
                    return;
                }
                bool acked = false;
                std::string result;
                for (int i = 0; i < 40; ++i) {
                    std::ifstream ack(dir + "/ack");
                    std::ostringstream ack_out;
                    ack_out << ack.rdbuf();
                    const std::string body = ack_out.str();
                    if (complete_record(body) && read_key(body, "session") == session &&
                        read_key(body, "seq") == std::to_string(seq) && access(path.c_str(), F_OK) != 0) {
                        result = read_key(body, "result");
                        acked = !result.empty();
                        break;
                    }
                    usleep(25000);
                }
                if (!acked) {
                    job->command_result = "unknown";
                    job->ok = false;
                    job->done.store(true);
                    wake();
                    return;
                }
                job->command_result = result;
                if (result != "ok") {
                    job->ok = false;
                    job->done.store(true);
                    wake();
                    return;
                }
            }
            std::ifstream status(dir + "/status");
            std::ostringstream status_out;
            status_out << status.rdbuf();
            const std::string text = status_out.str();
            std::ifstream list(dir + "/list");
            std::ostringstream list_out;
            list_out << list.rdbuf();
            const std::string listed = list_out.str();
            job->ok = complete_record(text) && complete_record(listed) && !read_key(text, "state").empty() &&
                      read_key(text, "session") == session && read_key(listed, "session") == session;
            if (job->ok) {
                job->state = read_key(text, "state");
                job->title = read_key(text, "title");
                job->artist = read_key(text, "artist");
                job->file = read_key(text, "file");
                job->position = std::atoi(read_key(text, "position").c_str());
                job->duration = std::atoi(read_key(text, "duration").c_str());
                job->index = std::atoi(read_key(text, "index").c_str());
                job->count = std::atoi(read_key(text, "count").c_str());
                if (read_key(text, "art") == "present")
                    job->artwork = dir + "/art.bmp";
                std::istringstream in(listed);
                std::string line;
                while (std::getline(in, line)) {
                    if (line == "end" || line.rfind("count=", 0) == 0)
                        continue;
                    const auto tab = line.find('\t');
                    const auto tab2 = tab == std::string::npos ? std::string::npos : line.find('\t', tab + 1);
                    if (tab == std::string::npos || tab2 == std::string::npos)
                        continue;
                    Track track;
                    track.name = line.substr(tab + 1, tab2 - tab - 1);
                    track.path = line.substr(tab2 + 1);
                    job->tracks.push_back(std::move(track));
                }
                DIR* handle = opendir(current.c_str());
                if (handle != nullptr) {
                    while (const dirent* ent = readdir(handle)) {
                        if (ent->d_name[0] == '.')
                            continue;
                        const std::string path = current + "/" + ent->d_name;
                        struct stat st;
                        if (lstat(path.c_str(), &st) != 0 || S_ISLNK(st.st_mode) || !S_ISDIR(st.st_mode))
                            continue;
                        job->folders.push_back(ent->d_name);
                    }
                    closedir(handle);
                }
            }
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
        if (current_ != root_) {
            const auto slash = current_.find_last_of('/');
            current_ = slash == std::string::npos ? root_ : current_.substr(0, slash);
            if (current_.size() < root_.size())
                current_ = root_;
            row_ = 0;
            artwork_.clear();
            scan_current();
            return true;
        }
        leave();
        return true;
    }
    if (action == Action::Menu)
        return false;
    const int extra = 6;
    const int rows = static_cast<int>(folders_.size() + tracks_.size()) + extra;
    if ((action == Action::Up || action == Action::Down) && rows > 0) {
        row_ = (row_ + (action == Action::Down ? 1 : rows - 1)) % rows;
        return true;
    }
    if (action == Action::Confirm) {
        bool pending = helper_starting_ || job_has_command_;
        {
            std::lock_guard<std::mutex> lock(cmd_mu_);
            pending = pending || !pending_cmds_.empty();
        }
        if (pending)
            return true;
        if (!helper_ok_) {
            wants_player_ = true;
            return true;
        }
        const int folder_count = static_cast<int>(folders_.size());
        const int track_count = static_cast<int>(tracks_.size());
        if (row_ >= 0 && row_ < folder_count) {
            current_ += "/" + folders_[static_cast<std::size_t>(row_)];
            row_ = 0;
            artwork_.clear();
            scan_current();
            return true;
        }
        if (row_ >= folder_count && row_ < folder_count + track_count) {
            artwork_.clear();
            send("play " + tracks_[static_cast<std::size_t>(row_ - folder_count)].path);
            return true;
        }
        const int base = folder_count + track_count;
        if (row_ == base)
            send(state_ == "playing" ? "pause" : "resume");
        else if (row_ == base + 1)
            send("stop");
        else if (row_ == base + 2) {
            artwork_.clear();
            send("prev");
        } else if (row_ == base + 3) {
            artwork_.clear();
            send("next");
        }
        else if (row_ == base + 4) {
            podcasts_ = !podcasts_;
            root_ = podcasts_ ? podcast_root() : music_root();
            current_ = root_;
            row_ = 0;
            scan_current();
        } else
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
    PresentItem place;
    place.title = podcasts_ ? "Podcasts" : "Music";
    place.detail = current_;
    place.role = PresentRole::Status;
    rows.push_back(place);
    for (int i = 0; i < static_cast<int>(folders_.size()); ++i) {
        PresentItem item;
        item.title = "Folder";
        item.detail = folders_[static_cast<std::size_t>(i)];
        item.role = PresentRole::Option;
        item.selected = i == row_;
        rows.push_back(item);
    }
    for (int i = 0; i < static_cast<int>(tracks_.size()); ++i) {
        PresentItem item;
        item.title = "Track";
        item.detail = tracks_[static_cast<std::size_t>(i)].name;
        item.role = PresentRole::Status;
        item.selected = static_cast<int>(folders_.size()) + i == row_;
        rows.push_back(item);
    }
    const char* actions[] = {"Play or pause", "Stop", "Previous", "Next",
                             podcasts_ ? "Music library" : "Podcasts", "Standalone player"};
    const int base = static_cast<int>(folders_.size() + tracks_.size());
    for (int i = 0; i < 6; ++i) {
        PresentItem item;
        item.title = actions[i];
        item.detail = i == 5 ? "Open the existing Music Player" : "";
        item.role = PresentRole::Option;
        item.selected = row_ == base + i;
        rows.push_back(item);
    }
    if (!helper_ok_ && tracks_.empty() && folders_.empty()) {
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

std::string MusicPanel::artwork_path() const {
    return artwork_;
}

#ifdef ZLYME_UI_HOST_TEST
std::string MusicPanel::host_state() const {
    bool pending = helper_starting_ || job_;
    {
        std::lock_guard<std::mutex> lock(cmd_mu_);
        pending = pending || !pending_cmds_.empty();
    }
    if (pending)
        return "pending";
    if (tracks_.empty() && folders_.empty())
        return "empty";
    if (state_ == "playing")
        return "playing";
    if (state_ == "paused")
        return "paused";
    if (current_ != root_)
        return "folder";
    return "library";
}
#endif

}  // namespace zlyme
