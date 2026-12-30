#pragma once

#include "os_status.h"

#include <atomic>
#include <string>
#include <vector>

namespace zlyme {

enum class SettingsSection {
    Network, WifiNetworks, WifiCountry, Bluetooth, Proxy, SshAuth, SambaAuth, Syncthing,
    Audio, System, Advanced, Timezone, Update, Games, RetroAchievements, Recovery, Display
};

enum class SettingsActionKind {
    None, Open, OpenControllers, OpenStorage, WifiScan, WifiReconnect, WifiDisconnect, WifiSetCountry,
    WifiConnect, WifiConnectSecret, WifiSetLog, BluetoothScan, BluetoothPair, BluetoothConnect,
    BluetoothDisconnect, AudioSetSink, SystemSetTimezone,
    ProxyEnable, ProxyDisable, ProxyProtocol, ProxySetHost, ProxySetPort, ProxyTest,
    SshSet, SshClear, SambaSet,
    SystemSetFlag, ConfigBackup, UpdateCancel, GamesSetFlag, RaSetFlag, RaSetUser, RaSetPassword,
    GameCleanup, GameResetPortmaster, UpdateSetChannel, UpdateCheck,
    UpdateDownload, UpdateReboot, UpdateLater, WifiForget, BluetoothForget,
    GamesReset, DisplayReset, SystemReset, RaReset, RaAuthenticate, RaSync
};

struct SettingsAction {
    SettingsActionKind kind = SettingsActionKind::None;
    SettingsSection section = SettingsSection::Network;
    std::string value;
    // Escaped SSID from the owner, used with the saved profile ID.
    std::string expected{};
    // Transient secret. Never copied into markup, logs or saved UI state.
    std::string secret{};
    // Second Confirm on a destructive or download action.
    bool confirmed = false;
};

enum class SettingsForm { Status, Submenu, Command, Value, Nav };

struct SettingsRow {
    std::string title;
    std::string detail;
    SettingsAction action;
    SettingsForm form = SettingsForm::Status;
    std::vector<std::string> choices;
    std::vector<std::string> choice_ids;
    int choice = -1;
};

enum class SettingsOutcome { Read, Verified, Failed, Partial, Cancelled };

struct SettingsResult {
    SettingsSection section = SettingsSection::Network;
    std::vector<SettingsRow> rows;
    SettingsOutcome outcome = SettingsOutcome::Read;
    std::string message;
};

// Synchronous, worker-only. Open is navigation and needs only read_settings
// for the destination. Actions return a refreshed snapshot of their section.
SettingsResult read_settings(SettingsSection section, std::atomic<bool>* cancel = nullptr);
SettingsResult apply_settings(const SettingsAction& action, std::atomic<bool>* cancel = nullptr);

}  // namespace zlyme
