#include "session_error.h"

#include <fstream>
#include <iostream>
#include <string>
#include <unistd.h>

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

}  // namespace

int main() {
    const std::string dir = "/tmp/zlyme-session-error-test";
    const std::string path = dir + "/ui-error";
    std::string cmd = "rm -rf " + dir + " && mkdir -p " + dir;
    if (std::system(cmd.c_str()) != 0)
        return 1;

    write_record(path, "zlyme-ui-error 1\nkind=launch-rejected\nend\n");
    expect(zlyme::take_session_error(path) == "Launch rejected", "rejected launch message");
    expect(access(path.c_str(), F_OK) != 0, "rejected record was left in place");

    write_record(path, "zlyme-ui-error 1\nkind=pak-failed\nend\n");
    expect(zlyme::take_session_error(path) == "Game could not start", "failed pak message");

    write_record(path, "zlyme-ui-error 1\nkind=launch-rejected\nend\nextra\n");
    expect(zlyme::take_session_error(path).empty(), "trailing text was accepted");

    write_record(path, "zlyme-ui-error 1\nkind=<b>no</b>\nend\n");
    expect(zlyme::take_session_error(path).empty(), "unknown kind was accepted");

    expect(zlyme::take_session_error(path).empty(), "a missing record produced a message");

    std::system(("rm -rf " + dir).c_str());
    if (failures != 0)
        return 1;
    std::cout << "session error ok\n";
    return 0;
}
