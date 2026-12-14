#pragma once

#include "shell_model.h"

namespace zlyme {

// One read of the OS volume and brightness commands. Not used by a frame tick.
Status read_os_status();

}  // namespace zlyme
