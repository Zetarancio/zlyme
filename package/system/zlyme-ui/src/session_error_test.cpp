#include "session_error.h"

#include <fstream>
#include <iostream>
#include <string>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

namespace {

int failures = 0;

void expect(bool ok, const char* message) {
    if (!ok) {
        std::cerr << "session-error: " << message << '\n';
        ++failures;
    }
}

void write_record(const std::string& path, const std::string& body) {
    std::ofstream out(path);
    out << body;
}

bool path_exists(const std::string& path) {
    struct stat st;
    return lstat(path.c_str(), &st) == 0;
}

bool owned_dir(const std::string& dir, const std::string& created) {
    if (dir != created)
        return false;
    struct stat st;
    return lstat(dir.c_str(), &st) == 0 && S_ISDIR(st.st_mode) && !S_ISLNK(st.st_mode) &&
           st.st_uid == geteuid();
}

void cleanup(const std::string& dir, const std::string& created, const std::vector<std::string>& children) {
    if (!owned_dir(dir, created))
        return;
    chmod(dir.c_str(), 0700);
    for (const std::string& child : children)
        unlink(child.c_str());
    rmdir(dir.c_str());
}

}  // namespace

int main() {
    char tmpl[] = "/tmp/zlyme-session-error-XXXXXX";
    if (mkdtemp(tmpl) == nullptr)
        return 1;
    const std::string created(tmpl);
    const std::string dir = created;
    const std::string path = dir + "/ui-error";
    const std::string target = dir + "/target";
    const std::string nested = dir + "/nested";
    const std::vector<std::string> children = {path, target, nested};

    if (!owned_dir(dir, created))
        return 1;

    write_record(path, "zlyme-ui-error 1\nkind=launch-rejected\nend\n");
    expect(zlyme::take_session_error(path) == "Launch rejected", "rejected launch message");
    expect(!path_exists(path), "rejected record was left in place");

    write_record(path, "zlyme-ui-error 1\nkind=pak-failed\nend\n");
    expect(zlyme::take_session_error(path) == "Game could not start", "failed pak message");
    expect(!path_exists(path), "failed pak record was left in place");

    write_record(path, "zlyme-ui-error 1\nkind=launch-rejected\nend\nextra\n");
    expect(zlyme::take_session_error(path).empty(), "trailing text was accepted");

    write_record(path, "zlyme-ui-error 1\nkind=<b>no</b>\nend\n");
    expect(zlyme::take_session_error(path).empty(), "unknown kind was accepted");

    expect(zlyme::take_session_error(path).empty(), "a missing record produced a message");

    write_record(target, "zlyme-ui-error 1\nkind=launch-rejected\nend\n");
    expect(symlink(target.c_str(), path.c_str()) == 0, "the symlink fixture was not created");
    expect(zlyme::take_session_error(path).empty(), "a symlink record produced a message");
    expect(path_exists(path), "the symlink path was removed");
    expect(path_exists(target), "the symlink target was removed");
    unlink(path.c_str());

    write_record(path, std::string(160, 'x'));
    expect(zlyme::take_session_error(path).empty(), "an oversized record produced a message");

    expect(mkdir(path.c_str(), 0700) == 0, "the directory fixture was not created");
    expect(zlyme::take_session_error(path).empty(), "a directory record produced a message");
    expect(path_exists(path), "the directory path was removed");
    rmdir(path.c_str());

    expect(mkfifo(path.c_str(), 0600) == 0, "the fifo fixture was not created");
    expect(zlyme::take_session_error(path).empty(), "a fifo record produced a message");
    expect(path_exists(path), "the fifo path was removed");
    unlink(path.c_str());

    write_record(path, "zlyme-ui-error 1\nkind=launch-rejected\nend\n");
    expect(chmod(dir.c_str(), 0777) == 0, "the parent mode was not changed");
    expect(zlyme::take_session_error(path).empty(), "an untrusted parent produced a message");
    expect(path_exists(path), "an untrusted parent lost the record");
    expect(chmod(dir.c_str(), 0700) == 0, "the parent mode was not restored");
    expect(zlyme::take_session_error(path) == "Launch rejected", "a restored parent did not read the record");

    cleanup(dir, created, children);
    expect(!path_exists(dir), "the test directory was left in place");
    if (failures != 0)
        return 1;
    std::cout << "session error ok\n";
    return 0;
}
