// The player script, copied verbatim from MentorBee's original
// InAppWebView implementation. Do not edit it here without testing on
// both Android and iOS.
//
// The script talks to Flutter through `window.flutter_inappwebview.callHandler`.
// webview_flutter has no such object, so [kBridgeShimJs] defines a small
// shim with the same API that forwards every call over the
// [kBridgeChannelName] JavaScript channel. This keeps the script unchanged.

/// Name of the JavaScript channel the shim posts messages to.
const String kBridgeChannelName = 'YTBridge';

/// Defines `window.flutter_inappwebview.callHandler(name, data)` on top of
/// the webview_flutter JavaScript channel. Injected before [kPlayerJs].
const String kBridgeShimJs = """
  (function() {
    window.flutter_inappwebview = {
      callHandler: function(handlerName, data) {
        try {
          YTBridge.postMessage(JSON.stringify({
            handler: handlerName,
            args: data === undefined ? null : data
          }));
        } catch (e) {}
      }
    };
  })();
""";

/// Hides YouTube UI elements and reports video events to Flutter.
const String kPlayerJs = """
      (function() {
        function hideElements() {
          var elementsToHide = [
              '.ytp-fullscreen-button',
              '.ytp-large-play-button',
              '.ytp-large-play-button-red-bg',
              '.yt-uix-sessionlink',
              '.ytp-youtube-button',
              '.ytp-show-cards-title',
              '.ytp-player-content.videowall-endscreen',
              '.html5-endscreen',
              '.ytp-endscreen-paginate.ytp-show-tiles',
              '.annotation-type-custom',
              '.annotation',
              '.iv-branding',
              '.branding-img-container',
              '.ytp-title-text',
              '.ytp-title-channel',
              '.ytp-gradient-bottom',
              '.ytp-svg-shadow',
              '.fullscreen-more-videos-endpoint',
              '.watch-on-youtube-button-wrapper',
              '.icon-share_arrow',
              '.ytmVideoInfoChannelContainer',
              '.ytmVideoInfoVideoTitleContainer',
              '.ytmVideoInfoLogoEnabled',
              '.ytmVideoInfoVideoTitle',
              '.ytmVideoInfoChannelTitle',
              '.fullscreen-action-menu',
              '.fullscreen-icon'
          ];

          elementsToHide.forEach(function(selector) {
            var els = document.querySelectorAll(selector);
            els.forEach(function(el) { el.style.display = 'none'; });
          });

          // Hide specific menu items but keep settings and CC buttons
          // Hide "Watch on YouTube" and "Share" menu items (usually items 4 and 5)
          var menuItems = document.querySelectorAll('.ytp-menuitem');
          if (menuItems.length > 4) {
            // Check text content to hide only specific items
            menuItems.forEach(function(item, index) {
              var text = item.innerText || item.textContent || '';
              if (text.toLowerCase().includes('watch on youtube') || 
                  text.toLowerCase().includes('share') ||
                  text.toLowerCase().includes('copy link')) {
                item.style.display = 'none';
              }
            });
          }
        }

        function hidePauseOverlay() {
          var overlays = document.getElementsByClassName('ytp-pause-overlay-container');
          for (var i = 0; i < overlays.length; i++) {
            overlays[i].style.display = 'none';
          }
        }

        // YouTube often creates the video element
        // after the page has finished loading, and may replace it, so keep
        // looking and attach the listeners to each element once.
        function bindVideo() {
          var video = document.querySelector('video');
          if (!video || video.ytBound) return;
          video.ytBound = true;

          video.addEventListener('timeupdate', function() {
            if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
              window.flutter_inappwebview.callHandler('onPositionChanged', { position: video.currentTime, duration: video.duration });
            }
          });
          video.addEventListener('pause', function() {
            hidePauseOverlay();
            if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
              window.flutter_inappwebview.callHandler('onPaused', { position: video.currentTime, duration: video.duration });
            }
          });
          video.addEventListener('ended', function() {
            if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
              window.flutter_inappwebview.callHandler('onEnded', { position: video.duration, duration: video.duration });
            }
          });
          video.addEventListener('play', function() {
            setTimeout(hidePauseOverlay, 500);
            if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
              window.flutter_inappwebview.callHandler('onPlayed');
            }
            // Run hideElements less frequently to avoid interfering with settings/CC buttons
            if (!window.ytHideTimer) window.ytHideTimer = setInterval(hideElements, 1000);
          });

          // It may already be playing by the time it is found.
          if (!video.paused) {
            window.flutter_inappwebview.callHandler('onPlayed');
            if (!window.ytHideTimer) window.ytHideTimer = setInterval(hideElements, 1000);
          }
        }

        bindVideo();
        setInterval(bindVideo, 500);

        // Initial hide, but ensure settings and CC buttons remain visible
        hideElements();
        hidePauseOverlay();
        
        // Ensure settings and CC buttons are always visible
        function ensureControlsVisible() {
          var settingsButton = document.querySelector('.ytp-settings-button');
          var ccButton = document.querySelector('.ytp-subtitles-button');
          if (settingsButton) {
            settingsButton.style.display = '';
            settingsButton.style.visibility = 'visible';
            settingsButton.style.opacity = '1';
          }
          if (ccButton) {
            ccButton.style.display = '';
            ccButton.style.visibility = 'visible';
            ccButton.style.opacity = '1';
          }
        }
        
        // Ensure controls are visible after a short delay
        setTimeout(ensureControlsVisible, 1000);
        setInterval(ensureControlsVisible, 2000);

        // Detect YouTube error overlay and notify Flutter when present
        function checkError() {
          try {
            var errorWrap = document.querySelector('.ytp-error');
            var reason = document.querySelector('.ytp-error-content-wrap-reason');
            if (errorWrap) {
              var text = reason && reason.innerText ? reason.innerText : '';
              if (text.indexOf('153') !== -1 || text.toLowerCase().indexOf('video player configuration error') !== -1) {
                if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
                  window.flutter_inappwebview.callHandler('onError153');
                }
              }
            }
          } catch (e) {}
        }

        setInterval(checkError, 1000);
      })();
    """;
