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
