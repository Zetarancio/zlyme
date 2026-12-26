#pragma once

#include "shell_model.h"

namespace zlyme {

std::string tool_menu(Model& model, std::string& pending_return);
bool tool_available(int row);
bool launch_tool(int row);

} // namespace zlyme
