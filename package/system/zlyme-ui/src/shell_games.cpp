#include "shell_games.h"
#include "library.h"

#include <glib.h>

#include <algorithm>
#include <tuple>
#include <utility>

namespace zlyme {
namespace {

// Normalize before stripping marks: both precomposed and decomposed filenames
// match an unaccented query. Never use the folded string as a launch identity.
std::string fold(const std::string& text) {
    char* valid = g_utf8_make_valid(text.data(), static_cast<gssize>(text.size()));
    char* lower = g_utf8_casefold(valid, -1);
    char* normalized = g_utf8_normalize(lower, -1, G_NORMALIZE_ALL);
    std::string out;
    for (const char* p = normalized; *p; p = g_utf8_next_char(p)) {
        const auto type = g_unichar_type(g_utf8_get_char(p));
        if (type != G_UNICODE_NON_SPACING_MARK && type != G_UNICODE_SPACING_MARK &&
            type != G_UNICODE_ENCLOSING_MARK)
            out.append(p, g_utf8_next_char(p));
    }
    g_free(normalized);
    g_free(lower);
    g_free(valid);
    return out;
}

constexpr int kColumns = 8;
constexpr int kKeys = 40;
constexpr const char* kLower = "abcdefghijklmnopqrstuvwxyz0123456789";
constexpr const char* kUpper = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
constexpr const char* kSymbols = "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~    ";

int move_grid(int index, Action action, int cols, int count) {
    const int row = index / cols;
    if (action == Action::Left && index % cols)
        --index;
    else if (action == Action::Right && index % cols + 1 < cols && index + 1 < count)
        ++index;
    else if (action == Action::Up && row > 0)
        index -= cols;
    else if (action == Action::Down && (row + 1) * cols < count)
        index = std::min(index + cols, count - 1);
    return index;
}

std::string key_cell(const std::string& label, bool focus) {
    return std::string("<span class=\"picker-key") + (focus ? " selected" : "") +
           "\">" + rml_text(label) + "</span>";
}

} // namespace

void TextKeyboard::open(std::string title, std::string initial, bool secret, bool symbols) {
    title_ = std::move(title);
    draft_ = secret ? std::string() : std::move(initial);
    focused_ = 0;
    active_ = true;
    shift_ = false;
    secret_ = secret;
    symbols_ = symbols;
}

TextKeyboard::Result TextKeyboard::input(Action action) {
    if (action == Action::Back || action == Action::Menu) {
        clear();
        return Result::Cancel;
    }
    if (action == Action::Aux || (action == Action::Confirm && focused_ == 39))
        return Result::Submit;
    if (action != Action::Confirm) {
        focused_ = move_grid(focused_, action, kColumns, kKeys);
        return Result::Editing;
    }
    if (focused_ == 38) {
        if (!draft_.empty()) {
            std::size_t end = draft_.size() - 1;
            while (end && (static_cast<unsigned char>(draft_[end]) & 0xC0) == 0x80)
                --end;
            draft_.resize(end);
        }
    } else if (focused_ == 37) {
        if (symbols_)
            symbols_ = false;
        else if (shift_) {
            shift_ = false;
            symbols_ = true;
        } else
            shift_ = true;
    } else if (draft_.size() < 256) {
        const char* page = symbols_ ? kSymbols : shift_ ? kUpper : kLower;
        draft_.push_back(focused_ == 36 ? ' ' : page[focused_]);
    }
    return Result::Editing;
}

std::string TextKeyboard::markup() const {
    const char* labels[] = {"Space", symbols_ ? "Abc" : shift_ ? "Sym" : "Case", "Del", "Done"};
    const char* page = symbols_ ? kSymbols : shift_ ? kUpper : kLower;
    std::string out = "<div class=\"dialog-title\">" + rml_text(title_) +
                      "</div><div class=\"picker-draft\">" +
                      rml_text(secret_ ? std::string(draft_.size(), '*') : draft_) + "</div>";
    for (int i = 0; i < kKeys; ++i) {
        if (i % kColumns == 0)
            out += "<div class=\"picker-row\">";
        std::string glyph = i < 36 ? std::string(1, page[i]) : labels[i - 36];
        if (glyph == " ")
            glyph = "·";
        out += key_cell(glyph, i == focused_);
        if ((i + 1) % kColumns == 0)
            out += "</div>";
    }
    out += "<div class=\"picker-help\">A types · B cancels · Y confirms</div>";
    return out;
}

std::string TextKeyboard::finish() {
    std::string result;
    result.swap(draft_);
    clear();
    return result;
}

void TextKeyboard::clear() {
    draft_.clear();
    active_ = false;
    symbols_ = false;
}

void Question::open(std::string title, std::string text, std::string accept) {
    title_ = std::move(title);
    text_ = std::move(text);
    accept_ = std::move(accept);
    cancel_ = accept_.empty() ? "Close" : "Cancel";
    active_ = true;
    on_accept_ = false;
}

Question::Result Question::input(Action action) {
    if (action == Action::Left || action == Action::Up)
        on_accept_ = false;
    else if (action == Action::Right || action == Action::Down)
        on_accept_ = !accept_.empty();
    else if (action == Action::Confirm || action == Action::Back || action == Action::Menu) {
        active_ = false;
        return action == Action::Confirm && on_accept_ ? Result::Accepted : Result::Cancelled;
    }
    return Result::Waiting;
}

bool Question::says(const std::string& part) const {
    return active_ && (title_ + " " + text_).find(part) != std::string::npos;
}

std::string Question::markup() const {
    std::string out;
    if (!title_.empty())
        out += "<div class=\"dialog-title\">" + rml_text(title_) + "</div>";
    if (!text_.empty())
        out += "<div class=\"dialog-text\">" + rml_text(text_) + "</div>";
    out += "<div class=\"picker-row question\">" + key_cell(cancel_, !on_accept_);
    if (!accept_.empty())
        out += key_cell(accept_, on_accept_);
    return out + "</div><div class=\"picker-help\">" +
           (accept_.empty() ? "A or B closes" : "Left and Right choose · A selects · B cancels") + "</div>";
}

void GameSearch::build(const LibraryView& view, unsigned long long publication) {
    serial = publication;
    matches.clear();
    auto needle = fold(query);
    const auto first = needle.find_first_not_of(' ');
    if (first == std::string::npos)
        return;
    needle = needle.substr(first, needle.find_last_not_of(' ') - first + 1);
    std::vector<std::pair<std::string, std::size_t>> sorted;
    for (std::size_t i = 0; i < view.games.size(); ++i) {
        const auto& game = view.games[i];
        auto title = fold(display_game_name(game.name, game.relative));
        if (title.find(needle) != std::string::npos)
            sorted.emplace_back(std::move(title), i);
    }
    std::sort(sorted.begin(), sorted.end(), [&view](const auto& a, const auto& b) {
        const auto& ga = view.games[a.second];
        const auto& gb = view.games[b.second];
        return std::tie(a.first, ga.tag, ga.library, ga.relative) < std::tie(b.first, gb.tag, gb.library, gb.relative);
    });
    for (const auto& hit : sorted)
        matches.push_back(hit.second);
}

const GameRow* GameSearch::at(const LibraryView& view, unsigned long long publication, int selected) const {
    if (serial != publication || selected < 0 || static_cast<std::size_t>(selected) >= matches.size())
        return nullptr;
    const auto index = matches[static_cast<std::size_t>(selected)];
    return index < view.games.size() ? &view.games[index] : nullptr;
}

void AlphabetJump::add(const std::string& title, int row) {
    const auto folded = fold(title);
    const char first = folded.empty() ? '\0' : folded.front();
    const int i = first >= 'a' && first <= 'z' ? first - 'a' : 26;
    if (rows_[i] < 0)
        rows_[i] = row;
}

void AlphabetJump::open() {
    focused_ = 0;
    active_ = true;
}

int AlphabetJump::input(Action action) {
    if (action == Action::Back || action == Action::Menu)
        active_ = false;
    else if (action == Action::Confirm && rows_[focused_] >= 0) {
        active_ = false;
        return rows_[focused_];
    } else
        focused_ = move_grid(focused_, action, 7, 27);
    return -1;
}

std::string AlphabetJump::markup() const {
    std::string out = "<div class=\"dialog-title\">Jump to letter</div>";
    for (int i = 0; i < 27; ++i) {
        if (i % 7 == 0)
            out += "<div class=\"picker-row\">";
        const std::string label(1, i < 26 ? static_cast<char>('A' + i) : '#');
        out += rows_[i] < 0 ? key_cell("–", i == focused_) : key_cell(label, i == focused_);
        if ((i + 1) % 7 == 0 || i == 26)
            out += "</div>";
    }
    return out;
}

} // namespace zlyme
