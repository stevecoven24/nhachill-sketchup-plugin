# frozen_string_literal: true

require "net/http"
require "uri"
require "json"
require "timeout"

module Nhachill
  module Studio
    NATIVE_API_BASE = "https://api.nhachill.ai".freeze
    NATIVE_HTTP_TIMEOUT = 90
    LEGACY_RENDER_MODES = %w[2d floor_plan 3d annotate moodboard].freeze

    class NativeApiError < StandardError
      attr_reader :status

      def initialize(message, status = nil)
        super(message)
        @status = status
      end
    end

    def register_native_callbacks(dialog)
      dialog.add_action_callback("nativeAuthStatus") { |_context| emit_native_auth_status }
      dialog.add_action_callback("nativeLogin") do |_context, payload|
        native_login(parse_payload(payload))
      end
      dialog.add_action_callback("nativeVerifyOtp") do |_context, payload|
        native_verify_otp(parse_payload(payload))
      end
      dialog.add_action_callback("nativeLogout") { |_context| native_logout }
      dialog.add_action_callback("nativeLoadCatalog") { |_context| native_load_catalog }
      dialog.add_action_callback("nativeRender") do |_context, payload|
        native_render(parse_payload(payload))
      end
      dialog.add_action_callback("nativeSaveResult") do |_context, url|
        native_save_result(url.to_s)
      end
    end

    def emit_native_auth_status
      emit(
        "nativeAuth",
        state: @native_access_token.to_s.empty? ? "signed_out" : "connected",
        email: @native_email
      )
    end

    def native_login(payload)
      email = payload["email"].to_s.strip
      password = payload["password"].to_s
      raise NativeApiError, "Hãy nhập email và mật khẩu." if email.empty? || password.empty?

      native_async("nativeAuthError") do
        data = native_response_data(native_request(
          :post,
          "/api/auth/login",
          json: { email: email, password: password },
          auth: false
        ))
        if data["status"] == "PENDING_2FA" || data["accessToken"].to_s.empty?
          @native_pending_email = data["email"].to_s.empty? ? email : data["email"].to_s
          { event: "nativeAuth", payload: { state: "otp_required", email: @native_pending_email } }
        else
          native_apply_session(data, email)
          { event: "nativeAuth", payload: { state: "connected", email: @native_email } }
        end
      end
    rescue StandardError => e
      emit("nativeAuthError", message: e.message)
    end

    def native_verify_otp(payload)
      email = payload["email"].to_s.strip
      email = @native_pending_email.to_s if email.empty?
      code = payload["code"].to_s.strip
      raise NativeApiError, "Hãy nhập mã OTP." if email.empty? || code.empty?

      native_async("nativeAuthError") do
        data = native_response_data(native_request(
          :post,
          "/api/auth/login/verify-otp",
          json: { email: email, code: code },
          auth: false
        ))
        native_apply_session(data, email)
        { event: "nativeAuth", payload: { state: "connected", email: @native_email } }
      end
    rescue StandardError => e
      emit("nativeAuthError", message: e.message)
    end

    def native_apply_session(data, email)
      token = (data["accessToken"] || data["access_token"] || data["token"]).to_s
      raise NativeApiError, "Máy chủ không trả access token." if token.empty?

      @native_access_token = token
      @native_email = email
      @native_pending_email = nil
    end

    def native_logout
      @native_access_token = nil
      @native_email = nil
      @native_pending_email = nil
      emit("nativeAuth", state: "signed_out")
    end

    def native_load_catalog
      native_require_session!
      native_async("nativeCatalogError") do
        workflows = native_request(:get, "/api/render/workflows")
        presets = native_request(:get, "/api/render/presets")
        rooms = native_request(:get, "/api/render/room-types")
        quota = native_request(:get, "/api/render/quota")
        {
          event: "nativeCatalog",
          payload: {
            workflows: workflows,
            presets: presets,
            roomTypes: rooms,
            quota: quota
          }
        }
      end
    rescue StandardError => e
      emit("nativeCatalogError", message: e.message)
    end

    def native_render(payload)
      native_require_session!
      path = @capture_path.to_s
      raise NativeApiError, "Hãy chụp góc nhìn SketchUp trước." if path.empty? || !File.file?(path)

      workflow_code = payload["workflowCode"].to_s
      raise NativeApiError, "Hãy chọn công cụ render." if workflow_code.empty?

      slot = payload["slot"].to_s
      slot = "2d" if slot.empty?
      mode = LEGACY_RENDER_MODES.include?(slot) ? slot : "custom"
      emit("nativeJob", status: "uploading", progress: 8)

      native_async("nativeJob") do
        fields = [
          ["slot", slot],
          ["mode", mode],
          ["workflow_code", workflow_code],
          ["design_name", payload["designName"].to_s.empty? ? "SketchUp View" : payload["designName"].to_s]
        ]
        add_native_field(fields, "preset_id", payload["presetId"])
        add_native_field(fields, "custom_prompt", payload["customPrompt"])
        add_native_field(fields, "room_type", payload["roomType"])
        add_native_field(fields, "quality_tier", payload["qualityTier"])

        response = nil
        File.open(path, "rb") do |file|
          fields << ["image", file, { filename: File.basename(path), content_type: "image/png" }]
          response = native_request(:post, "/api/render/generate", form: fields)
        end
        response = native_response_data(response)
        job_id = (response["job_id"] || response["id"]).to_s
        raise NativeApiError, "Máy chủ không trả job render." if job_id.empty?

        UI.start_timer(0, false) { native_poll_job(job_id) }
        {
          event: "nativeJob",
          payload: {
            id: job_id,
            status: response["status"] || "queued",
            progress: 15,
            styleId: response["style_id"],
            designId: response["design_id"]
          }
        }
      end
    rescue StandardError => e
      emit("nativeJob", status: "failed", progress: 0, error: e.message)
    end

    def native_save_result(url)
      uri = URI.parse(url)
      raise NativeApiError, "Liên kết ảnh kết quả không hợp lệ." unless uri.is_a?(URI::HTTP) && uri.scheme == "https" && uri.host

      default_name = "Nhachill_Render_#{Time.now.strftime('%Y%m%d_%H%M%S')}.png"
      path = UI.savepanel("Lưu ảnh render Nhachill", "", default_name)
      return unless path

      path += ".png" if File.extname(path).empty?
      native_async("nativeSaveError") do
        File.binwrite(path, native_download(uri))
        { event: "nativeSaved", payload: { path: path } }
      end
    rescue StandardError => e
      emit("nativeSaveError", message: e.message)
    end

    def native_download(uri, redirects = 0)
      raise NativeApiError, "Ảnh kết quả chuyển hướng quá nhiều lần." if redirects > 4

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = 20
      http.read_timeout = NATIVE_HTTP_TIMEOUT
      response = http.request(Net::HTTP::Get.new(uri.request_uri))
      return response.body if response.is_a?(Net::HTTPSuccess)

      if response.is_a?(Net::HTTPRedirection) && response["location"]
        next_uri = URI.join(uri.to_s, response["location"])
        raise NativeApiError, "Liên kết chuyển hướng không an toàn." unless next_uri.scheme == "https"

        return native_download(next_uri, redirects + 1)
      end

      raise NativeApiError.new("Không tải được ảnh kết quả (HTTP #{response.code}).", response.code.to_i)
    rescue SocketError, IOError, SystemCallError, Timeout::Error => e
      raise NativeApiError, "Không tải được ảnh kết quả: #{e.message}"
    end

    def add_native_field(fields, name, value)
      text = value.to_s.strip
      fields << [name, text] unless text.empty?
    end

    def native_poll_job(job_id)
      return if @native_access_token.to_s.empty?

      Thread.new do
        begin
          job = native_response_data(native_request(:get, "/api/render/jobs/#{URI.encode_www_form_component(job_id)}"))
          raw_status = job["status"].to_s.downcase
          status = if %w[done completed complete succeeded success].include?(raw_status)
                     "done"
                   elsif %w[failed error cancelled canceled].include?(raw_status)
                     "failed"
                   else
                     raw_status.empty? ? "processing" : raw_status
                   end
          progress = status == "done" ? 100 : (status == "processing" ? 58 : 25)
          output_url = job["output_image_url"] || job["output_url"] || job["result_url"]
          UI.start_timer(0, false) do
            emit(
              "nativeJob",
              id: job_id,
              status: status,
              progress: progress,
              outputUrl: output_url,
              error: job["error"] || job["message"]
            )
            UI.start_timer(2.0, false) { native_poll_job(job_id) } unless %w[done failed].include?(status)
          end
        rescue StandardError => e
          UI.start_timer(0, false) do
            emit("nativeJob", id: job_id, status: "failed", progress: 0, error: e.message)
          end
        end
      end
    end

    def native_require_session!
      raise NativeApiError, "Hãy đăng nhập tài khoản Nhachill trước." if @native_access_token.to_s.empty?
    end

    def native_async(error_event, &block)
      Thread.new do
        begin
          result = block.call
          UI.start_timer(0, false) { emit(result.fetch(:event), result.fetch(:payload)) }
        rescue StandardError => e
          UI.start_timer(0, false) do
            @native_access_token = nil if e.respond_to?(:status) && e.status == 401
            payload = { message: e.message, httpStatus: e.respond_to?(:status) ? e.status : nil }
            payload.merge!(status: "failed", progress: 0, error: e.message) if error_event == "nativeJob"
            emit(error_event, payload)
          end
        end
      end
    end


    def native_response_data(value)
      return value unless value.is_a?(Hash)

      nested = value["data"]
      nested.is_a?(Hash) ? nested : value
    end

    def native_request(method, path, json: nil, form: nil, auth: true)
      uri = URI.join(NATIVE_API_BASE, path)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = 20
      http.read_timeout = NATIVE_HTTP_TIMEOUT
      request_class = method == :post ? Net::HTTP::Post : Net::HTTP::Get
      request = request_class.new(uri.request_uri)
      if auth
        native_require_session!
        request["Authorization"] = "Bearer #{@native_access_token}"
      end
      if json
        request["Content-Type"] = "application/json"
        request.body = JSON.generate(json)
      elsif form
        request.set_form(form, "multipart/form-data")
      end

      response = http.request(request)
      data = response.body.to_s.empty? ? {} : JSON.parse(response.body)
      return data if response.is_a?(Net::HTTPSuccess)

      detail = data["detail"] || data["error"] || data["message"] || "API HTTP #{response.code}"
      detail = detail["message"] || detail["detail"] || detail.to_json if detail.is_a?(Hash)
      raise NativeApiError.new(detail.to_s, response.code.to_i)
    rescue JSON::ParserError
      raise NativeApiError, "Phản hồi API không hợp lệ."
    rescue SocketError, IOError, SystemCallError, Timeout::Error => e
      raise NativeApiError, "Không kết nối được Nhachill API: #{e.message}"
    end
  end
end
