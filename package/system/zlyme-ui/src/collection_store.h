#pragma once

#include "library.h"
#include "text_store.h"

#include <string>

namespace zlyme {

inline constexpr char kFavoritesName[] = "Favorites";

// Existing collection files are one path per line under
// <library>/Collections/<name>.txt. This writer preserves order, missing
// lines and duplicate names on other cards. It never deletes a ROM or save.
bool collection_name_ok(const std::string& name);
std::string collection_line_for(const GameRow& game, const std::string& owner);

TextResult collection_add(const std::string& owner, const std::string& name, const GameRow& game,
                          std::string* error = nullptr, const std::string& volumes_file = {},
                          const std::string& expected_owner_volume = {},
                          const std::string& expected_game_volume = {});
// Re-read the live file immediately before publish. A changed selected
// row and an unrelated file edit stay distinct failures.
TextResult collection_add_checked(const std::string& owner, const std::string& name, const GameRow& game,
                                  const std::string& expected_owner_volume,
                                  const std::string& expected_game_volume, std::string* error = nullptr,
                                  const std::string& volumes_file = {});
bool collection_line_at(const std::string& owner, const std::string& name, int index, std::string* line);
TextResult collection_remove_at(const std::string& owner, const std::string& name, int index,
                                const std::string& expected_line, std::string* error = nullptr,
                                const std::string& volumes_file = {},
                                const std::string& expected_owner_volume = {},
                                const std::string& expected_game_volume = {},
                                const std::string& game_library = {});
bool collection_contains(const LibraryView& view, const std::string& owner, const std::string& name,
                         const GameRow& game);

}  // namespace zlyme
