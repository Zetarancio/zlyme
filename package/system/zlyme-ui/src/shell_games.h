#pragma once

#include "shell_model.h"

#include <array>
#include <string>
#include <vector>

namespace zlyme {

struct LibraryView;
struct GameRow;

// Drafts are in memory. A secret draft is never exposed by the renderer.
class TextKeyboard {
public:
    enum class Result { Editing, Submit, Cancel };
    void open(std::string title, std::string initial, bool secret = false, bool symbols = false);
    Result input(Action action);
    std::string markup() const;
    std::string finish();
    void clear();
    bool active() const { return active_; }

private:
    std::string title_, draft_;
    int focused_ = 0;
    bool active_ = false, shift_ = false, secret_ = false, symbols_ = false;
};

struct GameSearch {
    std::string query;
    std::vector<std::size_t> matches;
    // Indices are valid only for this exact in-memory publication.
    unsigned long long serial = 0;
    int row = 0;
    void build(const LibraryView& view, unsigned long long publication);
    const GameRow* at(const LibraryView& view, unsigned long long publication, int row) const;
};

class AlphabetJump {
public:
    void add(const std::string& title, int row);
    void open();
    // Returns a row at confirm, otherwise -1; Back closes without selecting.
    int input(Action action);
    bool active() const { return active_; }
    std::string markup() const;
private:
    std::array<int, 27> rows_ = [] { std::array<int, 27> r; r.fill(-1); return r; }();
    int focused_ = 0;
    bool active_ = false;
};

} // namespace zlyme
