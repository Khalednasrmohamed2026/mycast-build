(function () {
  var qrScreen = document.getElementById("qr-screen");
  var qrContainer = document.getElementById("qrcode");
  var addressText = document.getElementById("address-text");
  var errorText = document.getElementById("error-text");
  var videoEl = document.getElementById("video-player");
  var imgEl = document.getElementById("image-viewer");
  var audioBox = document.getElementById("audio-box");
  var audioEl = document.getElementById("audio-player");

  function showQrScreen() {
    videoEl.pause();
    videoEl.removeAttribute("src");
    videoEl.load();
    videoEl.style.display = "none";

    audioEl.pause();
    audioEl.removeAttribute("src");
    audioBox.style.display = "none";

    imgEl.style.display = "none";
    imgEl.removeAttribute("src");

    qrScreen.style.display = "block";
  }

  function handleCast(data) {
    if (!data || !data.type) return;

    if (data.type === "stop") {
      showQrScreen();
      return;
    }
    if (data.type === "pause") {
      if (videoEl.style.display === "block") videoEl.pause();
      if (audioBox.style.display === "block") audioEl.pause();
      return;
    }
    if (data.type === "play") {
      if (videoEl.style.display === "block") videoEl.play();
      if (audioBox.style.display === "block") audioEl.play();
      return;
    }

    qrScreen.style.display = "none";
    errorText.innerText = "";

    if (data.type === "video" && data.url) {
      imgEl.style.display = "none";
      audioBox.style.display = "none";
      audioEl.pause();
      videoEl.style.display = "block";
      videoEl.src = data.url;
      videoEl.play();
    } else if (data.type === "image" && data.url) {
      videoEl.pause();
      videoEl.style.display = "none";
      audioEl.pause();
      audioBox.style.display = "none";
      imgEl.style.display = "block";
      imgEl.src = data.url;
    } else if (data.type === "audio" && data.url) {
      videoEl.pause();
      videoEl.style.display = "none";
      imgEl.style.display = "none";
      audioBox.style.display = "block";
      audioEl.src = data.url;
      audioEl.play();
    }
  }

  document.addEventListener("keydown", function (e) {
    if (e.keyCode === 461 || e.keyCode === 27) {
      if (qrScreen.style.display === "none") {
        showQrScreen();
      }
    }
  });

  window.onload = function () {
    var BridgeCtor = window.WebOSServiceBridge || window.PalmServiceBridge;
    if (!BridgeCtor) {
      addressText.innerText = "Bridge Not Available";
      errorText.innerText = "يجب تشغيل التطبيق على شاشة LG webOS";
      return;
    }

    var bridge = new BridgeCtor();
    bridge.onservicecallback = function (msg) {
      try {
        var res = JSON.parse(msg);
        if (res.returnValue === false) {
          errorText.innerText = "خطأ في الخدمة: " + (res.errorText || "Unknown");
          return;
        }
        if (res.event === "ready") {
          var payloadStr = JSON.stringify({ ip: res.ip, port: res.port });
          addressText.innerText = res.ip + ":" + res.port;
          qrContainer.innerHTML = "";
          if (typeof QRCode !== "undefined") {
            new QRCode(qrContainer, {
              text: payloadStr,
              width: 260,
              height: 260
            });
          } else {
            qrContainer.innerText = payloadStr;
          }
        } else if (res.event === "cast") {
          handleCast(res.payload);
        }
      } catch (err) {
        errorText.innerText = "Error: " + err.message;
      }
    };

    bridge.call(
      "luna://com.mycast.tvreceiver.service/start",
      JSON.stringify({ subscribe: true })
    );
  };
})();