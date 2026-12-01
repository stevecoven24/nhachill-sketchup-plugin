# frozen_string_literal: true

module Nhachill
  module Studio
    REMOTE_CAPTURE_LONG_EDGE = 1440
    REMOTE_BRIDGE_INTERVAL = 1.2

    def remote_studio_url
      query = URI.encode_www_form(
        host: "sketchup",
        plugin_version: VERSION,
        bridge: "1",
        source: "sketchup_plugin"
      )
      "#{STUDIO_URL}tools?#{query}"
    end

    def start_remote_bridge
      stop_remote_bridge
      @remote_bridge_nonce = SecureRandom.hex(20)
      @remote_bridge_timer = UI.start_timer(REMOTE_BRIDGE_INTERVAL, true) do
        inject_remote_bridge
      end
      UI.start_timer(0.4, false) { inject_remote_bridge }
    end

    def stop_remote_bridge
      return unless @remote_bridge_timer

      UI.stop_timer(@remote_bridge_timer)
      @remote_bridge_timer = nil
    rescue StandardError
      @remote_bridge_timer = nil
    ensure
      @remote_bridge_nonce = nil
    end

    def remote_bridge_ready(nonce)
      return unless secure_nonce_match?(nonce)

      @remote_bridge_seen = true
    end

    def inject_remote_bridge
      return unless @dialog && @dialog.visible? && @remote_bridge_nonce

      @dialog.execute_script(remote_bridge_script(@remote_bridge_nonce))
    rescue StandardError
      # Trang có thể đang chuyển route hoặc chưa tải xong; timer sẽ thử lại.
    end

    def capture_remote_viewport(nonce)
      raise "Phiên cầu nối không hợp lệ." unless secure_nonce_match?(nonce)

      model = Sketchup.active_model
      raise "Không có model SketchUp đang mở." unless model

      view = model.active_view
      viewport_width = [view.vpwidth.to_i, 1].max
      viewport_height = [view.vpheight.to_i, 1].max
      viewport_ratio = viewport_width.to_f / viewport_height

      if viewport_ratio >= 1.0
        width = REMOTE_CAPTURE_LONG_EDGE
        height = [(width / viewport_ratio).round, 1].max
      else
        height = REMOTE_CAPTURE_LONG_EDGE
        width = [(height * viewport_ratio).round, 1].max
      end

      path = File.join(Dir.tmpdir, "nhachill_studio_remote_capture.png")
      view.write_image(
        filename: path,
        width: width,
        height: height,
        antialias: true,
        transparent: false
      )

      page = model.pages.selected_page
      payload = {
        imageBase64: Base64.strict_encode64(File.binread(path)),
        mimeType: "image/png",
        filename: "sketchup-view-#{Time.now.strftime('%Y%m%d-%H%M%S')}.png",
        width: width,
        height: height,
        sceneName: page ? page.name.to_s : "Current View"
      }
      script = "window.__nhachillSketchupReceiveCapture && window.__nhachillSketchupReceiveCapture(#{JSON.generate(payload)})"
      @dialog.execute_script(script)
    rescue StandardError => e
      send_remote_bridge_error(e.message)
    end

    def send_remote_bridge_error(message)
      return unless @dialog

      script = "window.__nhachillSketchupBridgeError && window.__nhachillSketchupBridgeError(#{JSON.generate(message.to_s)})"
      @dialog.execute_script(script)
    rescue StandardError
      nil
    end

    def secure_nonce_match?(value)
      expected = @remote_bridge_nonce.to_s
      actual = value.to_s
      return false if expected.empty? || actual.bytesize != expected.bytesize

      difference = 0
      expected.bytes.zip(actual.bytes) { |left, right| difference |= left ^ right }
      difference.zero?
    end

    def remote_bridge_script(nonce)
      nonce_json = JSON.generate(nonce)
      version_json = JSON.generate(VERSION)
      <<~JAVASCRIPT
        (function () {
          var bridgeId = "nhachill-sketchup-host-bridge";
          var current = document.getElementById(bridgeId);
          if (current) {
            current.dataset.version = #{version_json};
            return;
          }

          var nonce = #{nonce_json};
          var style = document.createElement("style");
          style.id = bridgeId + "-style";
          style.textContent = [
            "#" + bridgeId + "{position:fixed;right:18px;bottom:18px;z-index:2147483646;width:242px;padding:12px;border:1px solid rgba(120,231,213,.42);border-radius:14px;background:rgba(10,14,16,.94);box-shadow:0 18px 55px rgba(0,0,0,.42);backdrop-filter:blur(12px);font-family:Segoe UI,Arial,sans-serif;color:#f4f6f5}",
            "#" + bridgeId + " .nh-row{display:flex;align-items:center;gap:9px;margin-bottom:9px}",
            "#" + bridgeId + " .nh-mark{width:28px;height:28px;display:grid;place-items:center;border-radius:9px;background:#78e7d5;color:#06110f;font-weight:900}",
            "#" + bridgeId + " strong{display:block;font-size:12px}",
            "#" + bridgeId + " small{display:block;margin-top:2px;color:#8e9999;font-size:9px}",
            "#" + bridgeId + " button{width:100%;padding:9px 10px;border:0;border-radius:9px;background:#78e7d5;color:#06110f;font-size:11px;font-weight:800;cursor:pointer}",
            "#" + bridgeId + " button:hover{background:#9af1e4}",
            "#" + bridgeId + " .nh-status{margin-top:8px;color:#96a1a1;font-size:9px;line-height:1.4}",
            "#" + bridgeId + " .nh-preview{display:none;width:100%;max-height:90px;margin-top:8px;object-fit:cover;border-radius:8px;border:1px solid #283031}",
            "#" + bridgeId + ".nh-collapsed{width:auto;padding:8px}",
            "#" + bridgeId + ".nh-collapsed .nh-body{display:none}",
            "#" + bridgeId + " .nh-toggle{margin-left:auto;width:24px;height:24px;padding:0;border:1px solid #334041;background:transparent;color:#a8b2b1;font-size:13px}"
          ].join("");
          document.head.appendChild(style);

          var panel = document.createElement("section");
          panel.id = bridgeId;
          panel.dataset.version = #{version_json};
          panel.innerHTML = '<div class="nh-row"><span class="nh-mark">✦</span><div><strong>SketchUp Bridge</strong><small>Nhachill Studio v' + #{version_json} + '</small></div><button class="nh-toggle" type="button">−</button></div><div class="nh-body"><button class="nh-capture" type="button">Chụp góc nhìn SketchUp</button><button class="nh-home" type="button" style="margin-top:7px;background:#111827;color:#dce7ee;border:1px solid #263449">Danh mục Plugin</button><img class="nh-preview" alt="SketchUp viewport"><div class="nh-status">Mở một công cụ có ô tải ảnh, sau đó chụp góc nhìn.</div></div>';
          document.body.appendChild(panel);

          var status = panel.querySelector(".nh-status");
          var preview = panel.querySelector(".nh-preview");
          var captureButton = panel.querySelector(".nh-capture");
          panel.querySelector(".nh-home").addEventListener("click", function () {
            if (window.sketchup && typeof window.sketchup.showPluginHome === "function") window.sketchup.showPluginHome();
          });
          panel.querySelector(".nh-toggle").addEventListener("click", function () {
            panel.classList.toggle("nh-collapsed");
            this.textContent = panel.classList.contains("nh-collapsed") ? "+" : "−";
          });

          function dataUrlToFile(dataUrl, filename, mimeType) {
            var base64 = dataUrl.split(",")[1] || "";
            var bytes = window.atob(base64);
            var values = new Uint8Array(bytes.length);
            for (var i = 0; i < bytes.length; i += 1) values[i] = bytes.charCodeAt(i);
            return new File([values], filename, { type: mimeType || "image/png" });
          }

          function attachToCurrentTool(file) {
            var inputs = Array.prototype.slice.call(document.querySelectorAll('input[type="file"]'));
            var imageInputs = inputs.filter(function (input) {
              var accept = (input.getAttribute("accept") || "").toLowerCase();
              return !input.disabled && (!accept || accept.indexOf("image") >= 0 || accept.indexOf("png") >= 0 || accept.indexOf("jpeg") >= 0);
            });
            var input = imageInputs.length ? imageInputs[imageInputs.length - 1] : null;
            if (!input || typeof DataTransfer === "undefined") return false;
            var transfer = new DataTransfer();
            transfer.items.add(file);
            input.files = transfer.files;
            input.dispatchEvent(new Event("input", { bubbles: true }));
            input.dispatchEvent(new Event("change", { bubbles: true }));
            return true;
          }

          window.__nhachillSketchupReceiveCapture = function (payload) {
            try {
              var dataUrl = "data:" + (payload.mimeType || "image/png") + ";base64," + payload.imageBase64;
              var file = dataUrlToFile(dataUrl, payload.filename || "sketchup-view.png", payload.mimeType);
              window.__nhachillSketchupLastCapture = file;
              preview.src = dataUrl;
              preview.style.display = "block";
              var attached = attachToCurrentTool(file);
              status.textContent = attached
                ? "Đã chuyển ảnh vào công cụ đang mở: " + (payload.sceneName || "SketchUp View")
                : "Đã chụp ảnh. Hãy mở một công cụ có ô tải ảnh rồi bấm chụp lại.";
              captureButton.disabled = false;
              captureButton.textContent = "Chụp lại góc nhìn";
            } catch (error) {
              status.textContent = "Không gắn được ảnh: " + error.message;
              captureButton.disabled = false;
            }
          };

          window.__nhachillSketchupBridgeError = function (message) {
            status.textContent = "Lỗi SketchUp: " + message;
            captureButton.disabled = false;
            captureButton.textContent = "Thử chụp lại";
          };

          captureButton.addEventListener("click", function () {
            if (!window.sketchup || typeof window.sketchup.captureRemoteViewport !== "function") {
              status.textContent = "Cầu nối Ruby chưa sẵn sàng. Hãy khởi động lại SketchUp.";
              return;
            }
            captureButton.disabled = true;
            captureButton.textContent = "Đang chụp…";
            status.textContent = "Đang lấy viewport hiện tại từ SketchUp…";
            window.sketchup.captureRemoteViewport(nonce);
          });

          if (window.sketchup && typeof window.sketchup.remoteBridgeReady === "function") {
            window.sketchup.remoteBridgeReady(nonce);
          }
        })();
      JAVASCRIPT
    end
  end
end
