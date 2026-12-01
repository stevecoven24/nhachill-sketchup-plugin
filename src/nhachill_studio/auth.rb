# frozen_string_literal: true

require "json"
require "uri"

module Nhachill
  module Studio
    AUTH_PROFILE_URL = "https://api.nhachill.ai/api/user/profile".freeze
    AUTH_LOGOUT_URL = "https://api.nhachill.ai/api/auth/logout".freeze
    AUTH_QUOTA_URL = "https://api.nhachill.ai/api/render/quota".freeze
    AUTH_WORKFLOWS_URL = "https://api.nhachill.ai/api/render/workflows".freeze
    AUTH_APP_CONFIG_URL = "https://api.nhachill.ai/api/render/app-config".freeze
    PUBLIC_PRODUCTS_URL = "https://api.nhachill.ai/api/render/public/products".freeze
    AUTH_WINDOW_URL = "https://design.nhachill.ai/".freeze
    AUTH_INJECTION_INTERVAL = 1.5
    AUTH_INJECTION_LIMIT = 20

    def register_auth_callbacks(dialog)
      dialog.add_action_callback("openAuth") { |_context| open_auth_window(:probe) }
      dialog.add_action_callback("checkAuth") { |_context| check_auth_session }
      dialog.add_action_callback("logoutAuth") { |_context| open_auth_window(:logout) }
      dialog.add_action_callback("openStudioTool") do |_context, code|
        open_studio_tool(code.to_s)
      end
      dialog.add_action_callback("openConnectedStudio") { |_context| open_studio_window(AUTH_WINDOW_URL) }
    end

    def auth_status_payload
      if @auth_account
        {
          state: "connected",
          account: @auth_account,
          tools: @auth_tools || [],
          quota: @auth_quota,
          accessKnown: @auth_access_known == true,
          sessionOnly: true
        }
      else
        {
          state: "signed_out",
          account: nil,
          tools: [],
          quota: nil,
          accessKnown: false,
          sessionOnly: true
        }
      end
    end

    def open_auth_window(action = :probe)
      @auth_action = action
      if @auth_dialog && @auth_dialog.visible?
        focus_auth_dialog
        inject_auth_action
        emit("authWindow", state: action == :logout ? "signing_out" : "waiting")
        return
      end

      @auth_dialog = build_auth_dialog
      @auth_dialog.show
      focus_auth_dialog
      emit("authWindow", state: action == :logout ? "signing_out" : "waiting")
      schedule_auth_injection
    rescue StandardError => e
      emit("authError", message: "Không mở được cửa sổ đăng nhập: #{e.message}")
    end

    def build_auth_dialog
      dialog = UI::HtmlDialog.new(
        dialog_title: "Nhachill Studio — Đăng nhập",
        preferences_key: "com.nhachill.studio.auth.v021",
        scrollable: true,
        resizable: true,
        width: 1120,
        height: 760,
        min_width: 820,
        min_height: 620,
        style: UI::HtmlDialog::STYLE_WINDOW
      )
      dialog.add_action_callback("authProfile") do |_context, payload|
        handle_auth_profile(payload)
      end
      dialog.add_action_callback("authWorkspace") do |_context, payload|
        handle_auth_workspace(payload)
      end
      dialog.add_action_callback("authProbeStatus") do |_context, payload|
        handle_auth_probe_status(payload)
      end
      dialog.add_action_callback("authLogoutResult") do |_context, payload|
        handle_auth_logout_result(payload)
      end
      dialog.set_on_closed do
        stop_auth_injection
        @auth_dialog = nil
        @auth_action = nil
        emit("authWindow", state: "closed", connected: !@auth_account.nil?)
      end
      dialog.set_url(AUTH_WINDOW_URL)
      dialog
    end

    def check_auth_session
      if @auth_dialog && @auth_dialog.visible?
        @auth_action = :probe
        inject_auth_action
      else
        open_auth_window(:probe)
      end
    rescue StandardError => e
      emit("authError", message: "Không kiểm tra được phiên đăng nhập: #{e.message}")
    end

    def schedule_auth_injection
      stop_auth_injection
      @auth_injection_attempts = 0
      UI.start_timer(0.35, false) do
        focus_auth_dialog
        inject_auth_action
      end
      @auth_injection_timer = UI.start_timer(AUTH_INJECTION_INTERVAL, true) do
        @auth_injection_attempts += 1
        focus_auth_dialog if @auth_injection_attempts <= 3
        inject_auth_action
        stop_auth_injection if @auth_injection_attempts >= AUTH_INJECTION_LIMIT
      end
    end

    def focus_auth_dialog
      return unless @auth_dialog && @auth_dialog.visible?

      Sketchup.focus
      @auth_dialog.center
      @auth_dialog.bring_to_front
      UI.start_timer(0.2, false) do
        @auth_dialog.bring_to_front if @auth_dialog && @auth_dialog.visible?
      end
    rescue StandardError
      # Việc tải trang vẫn tiếp tục; người dùng có thể nhấn Hiện cửa sổ đăng nhập.
    end

    def stop_auth_injection
      return unless @auth_injection_timer

      UI.stop_timer(@auth_injection_timer)
      @auth_injection_timer = nil
    rescue StandardError
      @auth_injection_timer = nil
    end

    def inject_auth_action
      return unless @auth_dialog && @auth_dialog.visible?

      script = @auth_action == :logout ? auth_logout_script : auth_probe_script
      @auth_dialog.execute_script(script)
    rescue StandardError
      # Trang production có thể chưa tải xong. Bộ hẹn giờ sẽ thử lại.
    end

    def auth_probe_script
      profile_url = JSON.generate(AUTH_PROFILE_URL)
      quota_url = JSON.generate(AUTH_QUOTA_URL)
      workflows_url = JSON.generate(AUTH_WORKFLOWS_URL)
      app_config_url = JSON.generate(AUTH_APP_CONFIG_URL)
      products_url = JSON.generate(PUBLIC_PRODUCTS_URL)
      <<~JAVASCRIPT
        (function () {
          if (window.__nhachillSketchupAuthProbeInstalled) {
            if (typeof window.__nhachillSketchupCheckAuth === "function") {
              window.__nhachillSketchupCheckAuth();
            }
            return;
          }
          window.__nhachillSketchupAuthProbeInstalled = true;
          var profileUrl = #{profile_url};
          var quotaUrl = #{quota_url};
          var workflowsUrl = #{workflows_url};
          var appConfigUrl = #{app_config_url};
          var productsUrl = #{products_url};
          var report = function (name, value) {
            if (window.sketchup && typeof window.sketchup[name] === "function") {
              window.sketchup[name](JSON.stringify(value || {}));
            }
          };
          var optionalJson = function (url) {
            return window.fetch(url, {
              method: "GET",
              credentials: "include",
              headers: { "Accept": "application/json" }
            }).then(function (response) {
              if (!response.ok) return null;
              return response.json();
            }).catch(function () { return null; });
          };
          var check = function () {
            window.fetch(profileUrl, {
              method: "GET",
              credentials: "include",
              headers: { "Accept": "application/json" }
            }).then(function (response) {
              if (response.ok) {
                return response.json().then(function (data) {
                  report("authProfile", data);
                  return window.Promise.all([
                    optionalJson(quotaUrl),
                    optionalJson(workflowsUrl),
                    optionalJson(appConfigUrl),
                    optionalJson(productsUrl)
                  ]).then(function (parts) {
                    report("authWorkspace", {
                      profile: data,
                      quota: parts[0],
                      workflows: parts[1],
                      appConfig: parts[2],
                      products: parts[3]
                    });
                    if (window.__nhachillSketchupAuthTimer) {
                      window.clearInterval(window.__nhachillSketchupAuthTimer);
                      window.__nhachillSketchupAuthTimer = null;
                    }
                  });
                });
              }
              report("authProbeStatus", {
                state: response.status === 401 || response.status === 403 ? "signed_out" : "unavailable",
                status: response.status
              });
            }).catch(function () {
              report("authProbeStatus", { state: "network_error" });
            });
          };
          window.__nhachillSketchupCheckAuth = check;
          check();
          window.__nhachillSketchupAuthTimer = window.setInterval(check, 2500);
        })();
      JAVASCRIPT
    end

    def auth_logout_script
      logout_url = JSON.generate(AUTH_LOGOUT_URL)
      <<~JAVASCRIPT
        (function () {
          if (window.__nhachillSketchupLogoutRunning) return;
          window.__nhachillSketchupLogoutRunning = true;
          window.fetch(#{logout_url}, {
            method: "POST",
            credentials: "include",
            headers: { "Accept": "application/json" }
          }).then(function (response) {
            if (window.sketchup && typeof window.sketchup.authLogoutResult === "function") {
              window.sketchup.authLogoutResult(JSON.stringify({ ok: response.ok, status: response.status }));
            }
          }).catch(function () {
            window.__nhachillSketchupLogoutRunning = false;
            if (window.sketchup && typeof window.sketchup.authLogoutResult === "function") {
              window.sketchup.authLogoutResult(JSON.stringify({ ok: false, status: 0 }));
            }
          });
        })();
      JAVASCRIPT
    end

    def handle_auth_profile(payload)
      data = parse_auth_payload(payload)
      account = extract_auth_account(data)
      raise "Nhachill chưa trả về hồ sơ người dùng hợp lệ." unless account

      @auth_account = account
      emit("authStatus", auth_status_payload)
    rescue StandardError => e
      emit("authError", message: "Không đọc được tài khoản: #{e.message}")
    end

    def handle_auth_workspace(payload)
      data = parse_auth_payload(payload)
      account = extract_auth_account(data["profile"] || data)
      raise "Nhachill chưa trả về hồ sơ người dùng hợp lệ." unless account

      @auth_account = account
      @auth_quota = extract_auth_quota(data["quota"])
      @auth_tools, @auth_access_known = extract_auth_tools(data)
      stop_auth_injection
      emit("authStatus", auth_status_payload)
      UI.start_timer(0.45, false) { close_auth_dialog }
    rescue StandardError => e
      emit("authError", message: "Không đồng bộ được workspace: #{e.message}")
    end

    def handle_auth_probe_status(payload)
      data = parse_auth_payload(payload)
      emit(
        "authProbe",
        state: data["state"].to_s,
        status: data["status"].to_i
      )
    rescue StandardError
      emit("authProbe", state: "unavailable", status: 0)
    end

    def handle_auth_logout_result(payload)
      data = parse_auth_payload(payload)
      if data["ok"]
        @auth_account = nil
        @auth_tools = []
        @auth_quota = nil
        @auth_access_known = false
        close_studio_dialog
        emit("authStatus", auth_status_payload)
        UI.start_timer(0.25, false) { close_auth_dialog }
      else
        @auth_action = nil
        emit(
          "authError",
          message: "Không thể đăng xuất khỏi Nhachill (HTTP #{data['status'].to_i}). Hãy thử lại."
        )
      end
    rescue StandardError => e
      emit("authError", message: "Không thể đăng xuất: #{e.message}")
    end

    def parse_auth_payload(payload)
      return payload if payload.is_a?(Hash)
      return {} if payload.nil? || payload.to_s.empty?

      JSON.parse(payload.to_s)
    rescue JSON::ParserError
      {}
    end

    def extract_auth_account(data)
      candidate = data
      candidate = candidate["data"] if candidate["data"].is_a?(Hash)
      candidate = candidate["user"] if candidate["user"].is_a?(Hash)
      candidate = candidate["profile"] if candidate["profile"].is_a?(Hash)

      email = safe_auth_text(candidate["email"], 180)
      id = safe_auth_text(candidate["id"] || candidate["user_id"] || candidate["uuid"], 120)
      return nil if email.empty? && id.empty?

      first_name = safe_auth_text(candidate["first_name"] || candidate["firstName"], 80)
      last_name = safe_auth_text(candidate["last_name"] || candidate["lastName"], 80)
      full_name = safe_auth_text(candidate["name"] || candidate["full_name"] || candidate["fullName"], 160)
      full_name = [first_name, last_name].reject(&:empty?).join(" ") if full_name.empty?
      full_name = email.split("@").first.to_s if full_name.empty?

      {
        id: id,
        email: email,
        name: full_name,
        plan: extract_plan_text(candidate)
      }
    end

    def extract_plan_text(candidate)
      raw = candidate["plan_name"] || candidate["plan_code"] || candidate["tier"] || candidate["plan"]
      if raw.is_a?(Hash)
        raw = raw["name"] || raw["code"] || raw["label"]
      end
      safe_auth_text(raw, 80)
    end

    def extract_auth_quota(raw)
      quota = unwrap_auth_hash(raw)
      return nil if quota.empty?

      remaining = first_auth_number(
        quota,
        %w[remaining_credits credits_remaining credit_balance available_credits credits balance]
      )
      used = first_auth_number(quota, %w[used_credits credits_used used])
      {
        remaining: remaining,
        used: used,
        label: remaining.nil? ? "Đã đồng bộ quota" : "#{remaining.to_i} credits"
      }
    end

    def extract_auth_tools(data)
      products = data["products"]
      products = products["products"] || products["data"] if products.is_a?(Hash)
      products = [] unless products.is_a?(Array)

      workflow_response_present = data.key?("workflows") && !data["workflows"].nil?
      workflow_tools = normalize_workflow_tools(data["workflows"])
      workflow_codes = workflow_tools.map { |tool| tool[:code] }

      profile = unwrap_auth_hash(data["profile"])
      quota = unwrap_auth_hash(data["quota"])
      plan_hints = [
        extract_plan_text(profile),
        safe_auth_text(quota["plan_code"] || quota["plan_name"] || quota["tier"], 80)
      ].reject(&:empty?).map(&:downcase)

      matching_product = products.find do |product|
        next false unless product.is_a?(Hash)

        code = safe_auth_text(product["code"], 80).downcase
        name = safe_auth_text(product["name"], 120).downcase
        next false if code.empty? && name.empty?

        plan_hints.any? do |hint|
          hint == code || hint == name || (!hint.empty? && name.include?(hint)) || (!code.empty? && hint.include?(code))
        end
      end

      app_config = unwrap_auth_hash(data["appConfig"])
      enabled_codes = extract_enabled_tool_codes(app_config)
      access_known = workflow_response_present || !matching_product.nil? || !enabled_codes.empty?
      source_products = products
      matching_product_codes = if matching_product && matching_product["tools"].is_a?(Array)
                                 matching_product["tools"].filter_map do |tool|
                                   safe_auth_text(tool.is_a?(Hash) ? tool["code"] : nil, 100)
                                 end.reject(&:empty?)
                               else
                                 []
                               end
      tools_by_code = {}

      source_products.each do |product|
        next unless product.is_a?(Hash) && product["tools"].is_a?(Array)

        product["tools"].each do |tool|
          next unless tool.is_a?(Hash)

          code = safe_auth_text(tool["code"], 100)
          next if code.empty?

          i18n = tool["label_i18n"].is_a?(Hash) ? tool["label_i18n"] : {}
          label = safe_auth_text(i18n["vi"] || tool["label"] || code, 160)
          available = if workflow_response_present
                        workflow_codes.include?(code)
                      elsif matching_product
                        matching_product_codes.include?(code)
                      elsif enabled_codes.empty?
                        false
                      else
                        enabled_codes.include?(code)
                      end
          tools_by_code[code] ||= {
            code: code,
            label: label,
            available: available,
            launchMode: "studio"
          }
        end
      end

      workflow_tools.each do |tool|
        existing = tools_by_code[tool[:code]]
        if existing
          existing[:available] = tool[:available]
          existing[:label] = tool[:label] unless tool[:label].empty?
        else
          tools_by_code[tool[:code]] = tool
        end
      end

      [tools_by_code.values, access_known]
    end

    def normalize_workflow_tools(raw)
      workflow_entries(raw).filter_map do |entry|
        code = safe_auth_text(
          entry["code"] || entry["workflow_code"] || entry["slug"] || entry["id"],
          100
        )
        next if code.empty?

        i18n = entry["label_i18n"].is_a?(Hash) ? entry["label_i18n"] : {}
        title_i18n = entry["title_i18n"].is_a?(Hash) ? entry["title_i18n"] : {}
        label = safe_auth_text(
          i18n["vi"] || title_i18n["vi"] || entry["label"] || entry["title"] || entry["name"] || code,
          160
        )
        {
          code: code,
          label: label,
          available: entry["enabled"] != false && entry["locked"] != true,
          launchMode: "studio"
        }
      end
    end

    def workflow_entries(value, depth = 0)
      return [] if value.nil? || depth > 5
      return value.flat_map { |entry| workflow_entries(entry, depth + 1) } if value.is_a?(Array)
      return [] unless value.is_a?(Hash)

      code = value["code"] || value["workflow_code"] || value["slug"]
      return [value] if code

      %w[workflows tools items entries data categories groups].flat_map do |key|
        workflow_entries(value[key], depth + 1)
      end
    end

    def extract_enabled_tool_codes(config)
      values = config["enabled_tools"] || config["allowed_tools"] || config["tools"] || []
      return [] unless values.is_a?(Array)

      values.filter_map do |entry|
        value = entry.is_a?(Hash) ? entry["code"] : entry
        code = safe_auth_text(value, 100)
        code unless code.empty?
      end
    end

    def unwrap_auth_hash(value)
      return {} unless value.is_a?(Hash)

      current = value
      3.times do
        nested = current["data"] || current["quota"] || current["user"] || current["profile"]
        break unless nested.is_a?(Hash)

        current = nested
      end
      current
    end

    def first_auth_number(hash, keys)
      keys.each do |key|
        value = hash[key]
        return value.to_f if value.is_a?(Numeric)
        return value.to_f if value.is_a?(String) && value.match?(/\A-?\d+(\.\d+)?\z/)
      end
      nil
    end

    def open_studio_tool(code)
      raise "Hãy đăng nhập Nhachill trước." unless @auth_account

      tool = (@auth_tools || []).find { |item| item[:code] == code }
      raise "Công cụ không thuộc danh mục đã đồng bộ." unless tool
      if @auth_access_known && !tool[:available]
        raise "Gói hiện tại chưa cho phép sử dụng công cụ này."
      end

      query = URI.encode_www_form(source: "sketchup", tool: code, plugin_version: VERSION)
      open_studio_window("#{AUTH_WINDOW_URL}?#{query}")
      emit("toolOpened", code: code, label: tool[:label])
    rescue StandardError => e
      emit("authError", message: e.message)
    end

    def open_studio_window(url)
      unless @auth_account
        open_auth_window(:probe)
        return
      end

      if @studio_dialog && @studio_dialog.visible?
        @studio_dialog.set_url(url)
        @studio_dialog.bring_to_front
        return
      end

      @studio_dialog = UI::HtmlDialog.new(
        dialog_title: "Nhachill Studio · Connected",
        preferences_key: "com.nhachill.studio.workspace",
        scrollable: true,
        resizable: true,
        width: 1280,
        height: 820,
        min_width: 920,
        min_height: 640,
        style: UI::HtmlDialog::STYLE_DIALOG
      )
      @studio_dialog.set_on_closed { @studio_dialog = nil }
      @studio_dialog.set_url(url)
      @studio_dialog.show
      @studio_dialog.center
    rescue StandardError => e
      emit("authError", message: "Không mở được công cụ Nhachill: #{e.message}")
    end

    def close_studio_dialog
      return unless @studio_dialog

      dialog = @studio_dialog
      @studio_dialog = nil
      dialog.close if dialog.visible?
    rescue StandardError
      @studio_dialog = nil
    end

    def safe_auth_text(value, maximum)
      value.to_s.encode("UTF-8", invalid: :replace, undef: :replace, replace: "").strip[0, maximum]
    end

    def close_auth_dialog
      stop_auth_injection
      return unless @auth_dialog

      dialog = @auth_dialog
      @auth_dialog = nil
      @auth_action = nil
      dialog.close if dialog.visible?
    rescue StandardError
      @auth_dialog = nil
      @auth_action = nil
    end
  end
end
