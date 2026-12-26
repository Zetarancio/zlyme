#pragma once

#include <string>

namespace Rml { class Element; }
namespace zlyme {

// Keep the cover inside the theme's stylesheet-owned pane.
void fit_game_art(Rml::Element* art, const std::string& path);
#ifdef ZLYME_UI_HOST_TEST
bool host_image_size(const std::string& path, int& w, int& h);
#endif

} // namespace zlyme
