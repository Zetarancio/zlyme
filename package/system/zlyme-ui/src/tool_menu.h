#pragma once

#include "shell_model.h"

namespace zlyme {

std::string tool_menu(Model& model, std::string& pending_return, std::string& artwork_name);
bool tool_available(int row);
bool tool_is_overlays(int row);
std::string tool_title(int row);
// The name of a PAK from the path of its launch.sh.
std::string tool_name(const std::string& launcher);
bool launch_tool(int row);

} // namespace zlyme
