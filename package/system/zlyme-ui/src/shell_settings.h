#pragma once

#include "os_status.h"

#include <atomic>
#include <string>
#include <vector>

namespace zlyme {

enum class SettingsSection {
    Network, WifiNetworks, Bluetooth, Proxy,
    Audio, System, Advanced, Timezone, Update, Games, RetroAchievements, Recovery, Display
};

enum class SettingsActionKind {
    None, Open, OpenControllers, OpenStorage, WifiScan, WifiReconnect, WifiDisconnect, WifiSetCountry,
    WifiConnect, WifiConnectSecret, WifiSetLog, BluetoothScan, BluetoothPair, BluetoothConnect,
    BluetoothDisconnect, AudioSetSink, SystemSetTimezone,
    ProxySetEnabled, ProxyProtocol, ProxySetHost, ProxySetPort, ProxyTest,
    SshSet, SshClear, SambaSet,
    SystemSetFlag, ConfigBackup, UpdateCancel, GamesSetFlag, RaSetFlag, RaSetUser, RaSetPassword,
    GameCleanup, GameResetPortmaster, UpdateSetChannel, UpdateCheck,
    UpdateDownload, UpdateReboot, UpdateLater, WifiForget, BluetoothForget,
    GamesReset, DisplayReset, SystemReset, RaReset, RaAuthenticate, RaSync,
    ConfigRestore, ResetSettings, FactoryReset, RecoveryArm, RecoveryDisarm, RecoveryStock,
    PowerOff, Restart, Dismiss, SessionTask
};

struct SettingsAction {
    SettingsActionKind kind = SettingsActionKind::None;
    SettingsSection section = SettingsSection::Network;
    std::string value;
    // Escaped SSID from the owner, used with the saved profile ID.
    std::string expected{};
    // Transient secret. Never copied into markup, logs or saved UI state.
    std::string secret{};
    // The person chose the action in its question.
    bool confirmed = false;
};

// Text edits a value through the keyboard. Note is one line of a bounded page.
enum class SettingsForm { Status, Submenu, Command, Value, Nav, Text, Note };

struct SettingsRow {
    std::string title;
    std::string detail;
    SettingsAction action;
    SettingsForm form = SettingsForm::Status;
    std::vector<std::string> choices;
    std::vector<std::string> choice_ids;
    int choice = -1;
    // Help line for the selected row. Empty uses the detail.
    std::string help{};
    // Contextual child page, filled when the parent was read. Its actions keep
    // the parent section and the exact identity of the row that owns them.
    std::vector<SettingsRow> options{};
};

enum class SettingsOutcome { Read, Verified, Failed, Partial, Cancelled };

struct SettingsResult {
    SettingsSection section = SettingsSection::Network;
    std::vector<SettingsRow> rows;
    SettingsOutcome outcome = SettingsOutcome::Read;
    std::string message;
    // What has to be asked before the action runs, and the word that accepts it.
    std::string question{};
    std::string accept{};
    // Work that needs the shell to be gone. The session runs it.
    std::string session_task{};
};

// Synchronous, worker-only. Open is navigation and needs only read_settings
// for the destination. Actions return a refreshed snapshot of their section.
SettingsResult read_settings(SettingsSection section, std::atomic<bool>* cancel = nullptr);
SettingsResult apply_settings(const SettingsAction& action, std::atomic<bool>* cancel = nullptr);

}  // namespace zlyme
