#pragma once

#include <string>

namespace Rml { class Element; }
namespace zlyme {

// Keep the cover inside the theme's stylesheet-owned pane.
void fit_game_art(Rml::Element* art, const std::string& path);

} // namespace zlyme
