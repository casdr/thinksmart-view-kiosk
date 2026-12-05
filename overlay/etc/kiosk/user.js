// Firefox kiosk settings
user_pref("browser.sessionstore.resume_from_crash", false);
user_pref("browser.sessionstore.max_resumed_crashes", 0);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("browser.aboutwelcome.enabled", false);
user_pref("trailhead.firstrun.didSeeAboutWelcome", true);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("toolkit.telemetry.reportingpolicy.firstRun", false);
user_pref("browser.translations.automaticallyPopup", false);
user_pref("media.autoplay.default", 0);
user_pref("dom.w3c_touch_events.enabled", 1);
user_pref("apz.allow_zooming", false);
user_pref("browser.gesture.pinch.in", "");
user_pref("browser.gesture.pinch.out", "");
user_pref("ui.popup.disable_autohide", false);
user_pref("signon.rememberSignons", false);
user_pref("app.update.enabled", false);
// GPU (WebRender on Mesa freedreno, Adreno 506) shows stale frames and flickers under cage (not retested under sway).
// Software WebRender is smooth enough for dashboards on this device.
user_pref("gfx.webrender.software", true);
