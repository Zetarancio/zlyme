#include "present.h"

#include "shell_model.h"

namespace zlyme {
namespace {

std::string item_markup(const PresentItem& item) {
    std::string cls = "row";
    if (item.role == PresentRole::Choice)
        cls += " choice";
    else if (item.role == PresentRole::Status)
        cls += " status";
    else if (item.role == PresentRole::Notice)
        cls += " notice";
    if (item.unavailable)
        cls += " unavailable";
    if (item.selected && !item.unavailable && item.role != PresentRole::Status && item.role != PresentRole::Notice)
        cls += " selected";
    std::string body = "<div class=\"" + cls + "\"><div class=\"present-title\">" + rml_text(item.title) + "</div>";
    if (!item.detail.empty())
        body += "<div class=\"present-detail\">" + rml_text(item.detail) + "</div>";
    body += "</div>";
    return body;
}

}  // namespace

std::string present_value_list(const std::vector<PresentItem>& rows, const std::string& help) {
    std::string body;
    for (const PresentItem& item : rows) {
        // Ordinary navigation and actions use the same 54 px row as Games and Tools.
        if (item.role == PresentRole::Nav || item.role == PresentRole::Option) {
            std::string cls = "row";
            if (item.unavailable)
                cls += " unavailable";
            if (item.selected && !item.unavailable)
                cls += " selected";
            body += "<div class=\"" + cls + "\">" + rml_text(item.title) + "</div>";
            continue;
        }
        if (item.role == PresentRole::Notice) {
            body += "<div class=\"note-line\">" + rml_text(item.title) + "</div>";
            continue;
        }
        std::string value = item.detail;
        if (item.role == PresentRole::Choice)
            value = item.pending ? "< " + item.detail + " · unsaved >" : "< " + item.detail + " >";
        std::string cls = "value-row";
        if (item.selected)
            cls += " selected";
        if (item.unavailable)
            cls += " unavailable";
        if (item.pending)
            cls += " pending";
        body += "<div class=\"" + cls + "\"><div class=\"value-label\">" + rml_text(item.title) +
                "</div><div class=\"value-current\">" + rml_text(value) + "</div></div>";
    }
    if (!help.empty())
        body += "<div class=\"help\">" + rml_text(help) + "</div>";
    return body;
}

int present_window(int row, int count, int visible) {
    if (visible < 1 || count <= visible || row < visible)
        return 0;
    const int max_start = count - visible;
    const int start = row - visible + 1;
    return start > max_start ? max_start : start;
}

std::vector<PresentItem> present_slice(const std::vector<PresentItem>& rows, int row, int visible) {
    const int count = static_cast<int>(rows.size());
    const int window = present_window(row, count, visible);
    std::vector<PresentItem> visible_rows;
    for (int i = window; i < count && i < window + visible; ++i)
        visible_rows.push_back(rows[static_cast<std::size_t>(i)]);
    return visible_rows;
}

std::string present_markup(const PresentView& view) {
    std::string body = "<div class=\"split\"><div class=\"split-options\">";
    for (const PresentItem& item : view.options)
        body += item_markup(item);
    body += "</div><div class=\"split-choices\">";
    for (const PresentItem& item : view.choices)
        body += item_markup(item);
    if (!view.notice.empty())
        body += "<div class=\"notice\">" + rml_text(view.notice) + "</div>";
    body += "</div></div>";
    if (!view.help.empty())
        body += "<div class=\"help\">" + rml_text(view.help) + "</div>";
    return body;
}

}  // namespace zlyme
