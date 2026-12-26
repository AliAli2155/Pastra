// Ads (Google AdSense) for the game and the written pages.
//
// While `on` is false no ad code is loaded and nothing is shown. Before it is
// set to true: Google has approved the site, the European consent message is
// published in AdSense (Privacy & messaging; the ad code brings it along) and
// the privacy page says who shows the ads (test/ads_test.dart checks this).
(function () {
  var on = false;
  var client = 'ca-pub-5206291492275788';

  // The ad units of the written pages, by the `data-ad` of their place.
  var units = { rules: '', about: '' };

  // Full-screen ads between two games need Google's extra OK (H5 Games Ads).
  var games = false;
  // How long the game waits for an answer when it asks for one, in ms.
  var patience = 2000;

  // The work in progress has no ads.
  if (!on || /^\/preview\//.test(window.location.pathname)) return;

  window.adsbygoogle = window.adsbygoogle || [];
  function tell(message) { window.adsbygoogle.push(message); }

  var script = document.createElement('script');
  script.async = true;
  script.crossOrigin = 'anonymous';
  script.src = 'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=' + client;
  document.head.appendChild(script);

  var places = document.querySelectorAll('[data-ad]');
  places.forEach(function (place) {
    var unit = units[place.dataset.ad];
    if (!unit) return;
    var ad = document.createElement('ins');
    ad.className = 'adsbygoogle';
    ad.style.display = 'block';
    ad.setAttribute('data-ad-client', client);
    ad.setAttribute('data-ad-slot', unit);
    ad.setAttribute('data-ad-format', 'auto');
    ad.setAttribute('data-full-width-responsive', 'true');
    place.appendChild(ad);
    tell({});
  });

  // Only the page of the game itself has no places.
  if (!games || places.length) return;

  // Asked by the game (lib/game/ad_breaks_web.dart). With an ad blocker
  // Google never answers: `ready` stays false and the game does not ask.
  var ready = false;
  tell({ preloadAdBreaks: 'on', sound: 'on', onReady: function () { ready = true; } });

  window.pastraAds = {
    ready: function () { return ready; },
    // Shows an ad if there is one, then calls done(shown), once.
    show: function (sound, done) {
      var shown = false, over = false;
      var timer = setTimeout(finish, patience);
      function finish() {
        if (over) return;
        over = true;
        clearTimeout(timer);
        if (shown) window.pastraSfx.hold(false);
        done(shown);
      }
      tell({ sound: sound ? 'on' : 'off' });
      tell({
        type: 'next',
        name: 'after_game',
        beforeAd: function () {
          shown = true;
          clearTimeout(timer);
          window.pastraSfx.hold(true);
        },
        adBreakDone: finish
      });
    }
  };
})();
