#pragma once

#include <string>

// Create PATH exclusively. An existing path is left untouched.
// Returns false and sets err on failure. A claimed path is empty until
// the caller writes it; abandon_screenshot_path removes that empty file.
bool claim_screenshot_path(const std::string& path, std::string* err);
void abandon_screenshot_path(const std::string& path);
