#include "recents.h"

#include <fstream>
#include <iostream>
#include <string>

#include <stdlib.h>
#include <unistd.h>

namespace {

int fails = 0;

void expect(bool ok, const char* message) {
    if (!ok) {
        std::cerr << "recents: " << message << '\n';
        fails += 1;
    }
}

bool exists(const std::string& path) { return std::ifstream(path).good(); }

std::string read_all(const std::string& path) {
    std::ifstream in(path);
    return std::string((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
}

void write_file(const std::string& path, const std::string& body) {
    std::ofstream out(path, std::ios::binary);
    out << body;
}

}  // namespace

int main() {
    char dir[] = "/tmp/zlyme-recents-XXXXXX";
    if (mkdtemp(dir) == nullptr)
        return 1;
    const std::string root = dir;
    const std::string aid = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    const std::string bid = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
    const std::string cid = "cccccccccccccccccccccccccccccccc";
    const std::string did = "dddddddddddddddddddddddddddddddd";
    const std::string eid = "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee";
    const std::string nid = "11111111111111111111111111111111";
    const std::string path = root + "/recents.tsv";
    const std::string receipt = root + "/exec-confirmed";
    expect(zlyme::load_recents(path).status == zlyme::RecentsStatus::Absent, "a missing file was not absent");
    zlyme::RecentRow alpha{"uuid-a", "Roms/GB/Alpha.gb", aid, {"kept"}};
    zlyme::RecentRow beta{"uuid-b", "Roms/GB/Alpha.gb", bid, {}};
    std::string error;
    expect(zlyme::publish_recents(path, {alpha, beta}, &error) == zlyme::PublishResult::Published,
           "two volumes were not stored");
    const zlyme::RecentsFile live = zlyme::load_recents(path);
    expect(live.status == zlyme::RecentsStatus::Ready && live.rows.size() == 2, "the stored rows were not read");
    expect(live.rows[0].volume == "uuid-a" && live.rows[1].volume == "uuid-b", "order was not kept");
    write_file(receipt, "zlyme-exec 1\nattempt=" + cid +
                            "\nvolume=uuid-a\nrelative=Roms/GB/Alpha.gb\ntag=GB\nemulator=gambatte\nend\n");
    zlyme::consume_launch_receipt(path, receipt);
    const zlyme::RecentsFile moved = zlyme::load_recents(path);
    expect(moved.rows.size() == 2 && moved.rows[0].attempt == cid && moved.rows[0].volume == "uuid-a",
           "a repeated game was not moved to the front");
    expect(moved.rows[0].extra.size() == 1 && moved.rows[0].extra[0] == "kept",
           "an unknown field was dropped");
    expect(!exists(receipt), "a published receipt was kept");
    write_file(receipt, "zlyme-exec 1\nattempt=" + cid +
                            "\nvolume=uuid-a\nrelative=Roms/GB/Alpha.gb\ntag=GB\nemulator=gambatte\nend\n");
    const std::string before = read_all(path);
    zlyme::consume_launch_receipt(path, receipt);
    expect(read_all(path) == before, "a repeated receipt reordered history");
    expect(!exists(receipt), "a repeated receipt was kept");
    std::vector<zlyme::RecentRow> many;
    for (int i = 0; i < 20; ++i) {
        zlyme::RecentRow row;
        row.volume = "uuid-m";
        row.relative = "Roms/GB/" + std::to_string(i) + ".gb";
        row.attempt = std::string(30, 'a') + "0123456789abcdef"[i / 16] + "0123456789abcdef"[i % 16];
        many.push_back(row);
    }
    expect(zlyme::publish_recents(path, many, &error) == zlyme::PublishResult::Published, "twenty rows were rejected");
    write_file(receipt, "zlyme-exec 1\nattempt=" + nid +
                            "\nvolume=uuid-new\nrelative=Roms/GB/New.gb\ntag=GB\nemulator=mgba\nend\n");
    zlyme::consume_launch_receipt(path, receipt);
    const zlyme::RecentsFile capped = zlyme::load_recents(path);
    expect(capped.rows.size() == 20 && capped.rows[0].relative == "Roms/GB/New.gb", "the cap did not keep the newest");
    expect(capped.rows.back().relative != "Roms/GB/19.gb", "the oldest row was kept past the cap");
    write_file(receipt, "zlyme-exec 1\nattempt=bad\nvolume=-\nrelative=Roms/GB/New.gb\ntag=GB\nemulator=mgba\nend\n");
    const std::string capped_bytes = read_all(path);
    zlyme::consume_launch_receipt(path, receipt);
    expect(read_all(path) == capped_bytes, "a dash volume was written");
    expect(exists(receipt), "a rejected receipt was deleted");
    write_file(path, "zlyme-recents 2\nuuid-a\tRoms/GB/Alpha.gb\taa\nend\n");
    write_file(receipt, "zlyme-exec 1\nattempt=" + did +
                            "\nvolume=uuid-a\nrelative=Roms/GB/Beta.gb\ntag=GB\nemulator=gambatte\nend\n");
    zlyme::consume_launch_receipt(path, receipt);
    expect(read_all(path).find("zlyme-recents 2\n") == 0, "a newer schema was rewritten");
    expect(exists(receipt), "a blocked receipt was deleted");
    zlyme::recents_set_fault(zlyme::PrefsFault::Rename);
    write_file(path, "zlyme-recents 1\nend\n");
    write_file(receipt, "zlyme-exec 1\nattempt=" + eid +
                            "\nvolume=uuid-a\nrelative=Roms/GB/Alpha.gb\ntag=GB\nemulator=gambatte\nend\n");
    zlyme::consume_launch_receipt(path, receipt);
    expect(read_all(path) == "zlyme-recents 1\nend\n", "a failed publish changed the file");
    zlyme::RecentRow broken = alpha;
    broken.attempt = "not-an-attempt";
    const std::string intact = read_all(path);
    expect(zlyme::publish_recents(path, {broken}, &error) == zlyme::PublishResult::Rejected,
           "an invalid attempt was published");
    expect(read_all(path) == intact, "a rejected candidate changed the live file");
    write_file(path, "zlyme-recents 1\nuuid-a\tRoms/GB/Alpha.gb\t" + aid + "\n");
    expect(zlyme::load_recents(path).status == zlyme::RecentsStatus::Invalid, "a missing end line was accepted");
    write_file(path, std::string("zlyme-recents 1\nuuid-a\tRoms/GB/Alpha.gb\t") + aid + "\nend\n");
    {
        std::string dup = read_all(path);
        dup.insert(dup.find("end\n"), "uuid-a\tRoms/GB/Alpha.gb\t" + bid + "\n");
        write_file(path, dup);
    }
    expect(zlyme::load_recents(path).status == zlyme::RecentsStatus::Invalid, "a duplicate key was accepted");
    expect(exists(receipt), "a failed publish discarded the receipt");
    write_file(path, "zlyme-recents 1\nend\n");
    write_file(receipt, "zlyme-exec 1\nattempt=" + eid +
                            "\nvolume=uuid-a\nrelative=Roms/GB/Alpha.gb\ntag=GB\nemulator=gambatte\nend\n");
    setenv("ZLYME_UI_SESSION", "1", 1);
    setenv("ZLYME_UI_RECENTS", path.c_str(), 1);
    setenv("ZLYME_EXEC_CONFIRMED", receipt.c_str(), 1);
    expect(zlyme::discard_launch_receipt(), "a leftover receipt was not discarded");
    zlyme::reload_recents_cache();
    expect(!exists(receipt), "Clear Recents kept a leftover receipt");
    expect(zlyme::recents_snapshot().rows.empty(), "a discarded receipt restored a recents row");
    unlink(path.c_str());
    unlink(receipt.c_str());
    rmdir(dir);
    if (fails != 0) {
        std::cerr << "recents failures " << fails << '\n';
        return 1;
    }
    std::cout << "recents ok\n";
    return 0;
}
