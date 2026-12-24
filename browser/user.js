// Firefox / LibreWolf prefs, applied at every start (linked into the profile by browser/setup.sh)

// Load chrome/userChrome.css and chrome/userContent.css
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);

// Tabs live in Sidebery: no built-in vertical tabs, and its sidebar opens on the left at startup
user_pref("sidebar.verticalTabs", false);
user_pref("sidebar.position_start", true);
user_pref("sidebar.backupState", "{\"command\":\"_3c078156-979c-498b-8990-85f7987dd929_-sidebar-action\",\"panelOpen\":true,\"launcherWidth\":0,\"launcherExpanded\":false,\"launcherVisible\":false}");
