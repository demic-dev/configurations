{ ... }:
{
  flake.homeModules.zen =
    { pkgs, inputs, ... }:
    let
    in
    {
      imports = [ inputs.zen-browser.homeModules.beta ];

      programs.zen-browser = {
        enable = true;
        setAsDefaultBrowser = true;

        policies = {
          AutofillAddressEnabled = false;
          AutofillCreditCardEnabled = false;
          DisableAppUpdate = true;
          DisableTelemetry = true;
          OfferToSaveLogins = false;
          EnableTrackingProtection = {
            Value = true;
            Locked = true;
            Cryptomining = true;
            Fingerprinting = true;
          };
        };

        profiles.default = {
          id = 0;
          isDefault = true;
          name = "Default Profile";
          path = "9xls3g71.Default Profile";

          # pocod writes poco.css into the profile's chrome/ folder, from the skin and accent.
          userChrome = ''
            @import "poco.css";
          '';

          # about:config prefs, extracted from the live profile's prefs.js and
          # filtered down to genuine preferences: volatile runtime state (update
          # timestamps, telemetry counters/IDs, sync/fxaccounts secrets, install
          # versions, one-shot migration flags, UI geometry) was deliberately
          # excluded so nothing stale or sensitive gets frozen into user.js.
          # Includes mod settings (mod.*/psu.*/theme.*/zen.mods.*).
          settings = {
            "browser.ctrlTab.sortByRecentlyUsed" = false;
            # Zen's own zen.tab-unloader.* is dead code since 1.23; this is Firefox's low-memory unloader.
            "browser.tabs.unloadOnLowMemory" = true;

            "browser.urlbar.showSearchSuggestionsFirst" = false;
            "browser.urlbar.suggest.engines" = true;
            "browser.urlbar.suggest.openpage" = true;
            "browser.urlbar.suggest.searches" = false;

            "dom.forms.autocomplete.formautofill" = true;
            "dom.security.https_only_mode" = true;

            "intl.accept_languages" = "it,en-us,en,fr,es";
            "layout.spellcheckDefault" = 0;
            "media.eme.enabled" = false;

            "network.trr.mode" = 2;
            "network.trr.uri" = "https://firefox.dns.nextdns.io/";
            "privacy.annotate_channels.strict_list.enabled" = true;
            "privacy.bounceTrackingProtection.mode" = 1;
            "privacy.clearOnShutdown_v2.formdata" = true;
            "privacy.fingerprintingProtection" = true;
            "privacy.query_stripping.enabled" = true;
            "privacy.query_stripping.enabled.pbmode" = true;
            "privacy.trackingprotection.allow_list.convenience.enabled" = false;
            "privacy.trackingprotection.consentmanager.skip.pbmode.enabled" = false;
            "privacy.trackingprotection.emailtracking.enabled" = true;
            "privacy.trackingprotection.socialtracking.enabled" = true;
            "sidebar.visibility" = "hide-sidebar";
            "signon.management.page.breach-alerts.enabled" = false;

            "theme.custom_menubutton.custom" = "url(chrome://branding/content/icon32.png)";
            "theme.custom_menubutton.default" = "";
            "theme.zen-minimal-exit-menu.enable-icon-visibility" = false;
            "toolkit.legacyUserProfileCustomizations.stylesheets" = true;

            "zen.tabs.ctrl-tab.ignore-essential-tabs" = true;
            "zen.tabs.select-recently-used-on-close" = false;
            "zen.view.compact.enable-at-startup" = true;
            "zen.view.use-single-toolbar" = false;

            # Audio Indicator Enhanced
            "zen.mods.AudioIndicatorEnhanced.audioWave.colorMuted" = "color-mix(in srgb, -moz-dialogtext 50%, rgb(129, 0, 0) 50%)";
            "zen.mods.AudioIndicatorEnhanced.audioWave.colorPlaying" = "-moz-dialogtext";
            "zen.mods.AudioIndicatorEnhanced.audioWave.enabled" = false;
            "zen.mods.AudioIndicatorEnhanced.audioWave.opacity" = "0.2";
            "zen.mods.AudioIndicatorEnhanced.bigEssentialIcons.enabled" = false;
            "zen.mods.AudioIndicatorEnhanced.hoverScaleAnimationEnabled" = true;
            "zen.mods.AudioIndicatorEnhanced.returnOldIcons" = true;
            "zen.mods.AudioIndicatorEnhanced.reverseAudioIcons" = false;

            # Better Find Bar Mod
            "theme-better_find_bar-enable_custom_background" = false;
            "theme.better_find_bar.custom_background" = "#112233";
            "theme.better_find_bar.hide_find_status" = false;
            "theme.better_find_bar.hide_found_matches" = false;
            "theme.better_find_bar.hide_highlight" = "not_hide";
            "theme.better_find_bar.hide_match_case" = "not_hide";
            "theme.better_find_bar.hide_match_diacritics" = "not_hide";
            "theme.better_find_bar.hide_whole_words" = "not_hide";
            "theme.better_find_bar.horizontal_position" = "default";
            "theme.better_find_bar.instant_animations" = false;
            "theme.better_find_bar.textbox_width" = "800";
            "theme.better_find_bar.transparent_background" = true;
            "theme.better_find_bar.vertical_position" = "top";
          };

          # https://zen-browser.app/mods
          mods = [
            "906c6915-5677-48ff-9bfc-096a02a72379" # Floating Status Bar
            "2317fd93-c3ed-4f37-b55a-304c1816819e" # Audio Indicator Enhanced
            "f7c71d9a-bce2-420f-ae44-a64bd92975ab" # Better Unloaded Tabs
            "9bbaab67-a2c8-4d79-837f-90cd72a8932a" # Big Essentials
          ];

          # extensions = {
          #   force = true;
          #   packages = with firefox-addons; [
          #     ublock-origin
          #     bitwarden
          #     clearurls
          #     leechblock-ng
          #     canvasblocker
          #     # youtube-recommended-videos # "Unhook — Remove YouTube Recommended & Shorts"
          #   ];
          #
          #   # uBlock Origin filter lists
          #   settings."uBlock0@raymondhill.net" = {
          #     force = true;
          #     settings.selectedFilterLists = [
          #       "user-filters"
          #       "ublock-filters"
          #       "ublock-badware"
          #       "ublock-privacy"
          #       "ublock-quick-fixes"
          #       "ublock-unbreak"
          #       "easylist"
          #       "easyprivacy"
          #       "urlhaus-1"
          #       "plowe-0"
          #     ];
          #   };
          # };
          #
          search = {
            force = true;
            default = "Hister";
            engines = {
              google.metaData.hidden = true;
              bing.metaData.hidden = true;
              ecosia.metaData.hidden = true;
              perplexity.metaData.hidden = true;
              qwant.metaData.hidden = true;
              wikipedia.metaData.hidden = true; # built-in "Wikipedia (en)"

              "Hister" = {
                name = "Hister";
                urls = [
                  {
                    template = "http://localhost:4433/?q={searchTerms}";
                  }
                ];
                definedAliases = [ "@hist" ];
              };

              "Wikipedia" = {
                name = "Wikipedia";
                urls = [
                  { template = "https://en.wikipedia.org/wiki/Special:Search?search={searchTerms}"; }
                ];
                definedAliases = [ "@wiki" ];
              };

              "Word Reference (en/it)" = {
                name = "Word Reference (en/it)";
                urls = [
                  { template = "https://www.wordreference.com/iten/{searchTerms}"; }
                  { template = "https://www.wordreference.com/enit/{searchTerms}"; }
                ];
                definedAliases = [ "@enit" ];
              };

              "NixOS Packages" = {
                name = "NixOS Packages";
                urls = [
                  { template = "https://search.nixos.org/packages?channel=unstable&type=packages&query={searchTerms}"; }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
                definedAliases = [ "@np" ];
              };

              "NixOS Options" = {
                name = "NixOS Options";
                urls = [
                  { template = "https://search.nixos.org/options?channel=unstable&type=options&query={searchTerms}"; }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
                definedAliases = [ "@no" ];
              };
            };
          };
        };
      };
    };
}
