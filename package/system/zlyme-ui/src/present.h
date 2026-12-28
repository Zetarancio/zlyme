#pragma once

#include <string>
#include <vector>

namespace zlyme {

// One native presentation. C++ chooses the item and its stable action id.
// The renderer does not read a label to decide what Confirm does.
enum class PresentRole { Nav, Option, Choice, Status, Notice };

struct PresentItem {
    std::string title;
    std::string detail;
    std::string action;
    bool selected = false;
    bool unavailable = false;
    bool pending = false;
    PresentRole role = PresentRole::Option;
};

struct PresentView {
    std::string help;
    std::string notice;
    std::vector<PresentItem> options;
    std::vector<PresentItem> choices;
};

std::string present_markup(const PresentView& view);
std::string present_value_list(const std::vector<PresentItem>& rows, const std::string& help);
int present_window(int row, int count, int visible);
std::vector<PresentItem> present_slice(const std::vector<PresentItem>& rows, int row, int visible);

}  // namespace zlyme
