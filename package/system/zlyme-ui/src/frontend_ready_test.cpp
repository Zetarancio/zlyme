#include "frontend_ready.h"

#include <fstream>
#include <iostream>
#include <string>

#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

static int failed;

static void expect(bool cond, const char* msg) {
    if (cond)
        return;
    std::cerr << "frontend-ready: " << msg << '\n';
    failed = 1;
}

static std::string read_file(const std::string& path) {
    std::ifstream in(path);
    std::string body;
    std::string line;
    while (std::getline(in, line))
        body += line + "\n";
    return body;
}

int main() {
    char dir[] = "/tmp/zlyme-ready.XXXXXX";
    if (mkdtemp(dir) == nullptr)
        return 1;
    const std::string root(dir);
    const std::string ready = root + "/frontend-ready";
    expect(!zlyme_publish_software_ready("", "/usr/bin/zlyme-ui"), "an empty path published");
    expect(!zlyme_publish_software_ready(ready.c_str(), "bad\nname"), "a newline frontend published");
    expect(access(ready.c_str(), F_OK) != 0, "a rejected publish created the record");
    expect(zlyme_publish_software_ready(ready.c_str(), "/usr/bin/zlyme-ui"), "the first present was not published");
    expect(read_file(ready) ==
               "frontend=/usr/bin/zlyme-ui\nsignal=software-ready\nnot-physical-scanout\n",
           "the record is not the software-ready contract");
    const std::string link = root + "/link";
    unlink(ready.c_str());
    symlink("/tmp/zlyme-ready-target", link.c_str());
    expect(!zlyme_publish_software_ready(link.c_str(), "/usr/bin/zlyme-ui"), "a symlink was replaced");
    struct stat st;
    expect(lstat(link.c_str(), &st) == 0 && S_ISLNK(st.st_mode), "the symlink was removed");
    std::string cmd = "rm -rf " + root;
    if (system(cmd.c_str()) != 0)
        return 1;
    return failed;
}
