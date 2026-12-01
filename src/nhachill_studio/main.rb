# frozen_string_literal: true

require "sketchup.rb"
require "json"
require "base64"
require "tmpdir"
require "securerandom"
require "uri"
require_relative "version"
require_relative "remote_bridge"
require_relative "native_api"

module Nhachill
  module Studio
    extend self

    PREFERENCES_KEY = "NhachillStudio".freeze
    STUDIO_URL = "https://design.nhachill.ai/".freeze
    CAPTURE_LONG_EDGE = 1600
    ASPECT_RATIOS = {
      "16:9" => [16.0 / 9.0, 1600, 900],
      "4:3" => [4.0 / 3.0, 1600, 1200],
      "1:1" => [1.0, 1400, 1400],
      "4:5" => [4.0 / 5.0, 1280, 1600],
      "9:16" => [9.0 / 16.0, 900, 1600]
    }.freeze

    def show_dialog
      if @dialog && @dialog.visible?
        @dialog.bring_to_front
        return
      end

      @dialog = build_dialog
      @dialog.show
      @dialog.center
    rescue StandardError => e
      UI.messagebox("Không thể mở Nhachill Studio:\n#{e.message}")
    end

    def build_dialog
      dialog = UI::HtmlDialog.new(
        dialog_title: "Nhachill Studio · SketchUp",
        preferences_key: "com.nhachill.studio",
        scrollable: false,
        resizable: true,
        width: 1420,
        height: 860,
        min_width: 1060,
        min_height: 680,
        style: UI::HtmlDialog::STYLE_DIALOG
      )
      dialog.set_file(plugin_home_path)
      register_callbacks(dialog)
      dialog.set_on_closed do
        @preview_generation = @preview_generation.to_i + 1
        @scene_preview_busy = false
        stop_remote_bridge
        @dialog = nil
      end
      dialog
    end

    def register_callbacks(dialog)
      dialog.add_action_callback("appReady") { |_context| bootstrap }
      dialog.add_action_callback("capture") do |_context, payload|
        capture_view(parse_payload(payload), true)
      end
      dialog.add_action_callback("openStudioCatalog") { |_context| open_studio_catalog }
      dialog.add_action_callback("openStudioTool") { |_context, code| open_studio_tool(code.to_s) }
      dialog.add_action_callback("showPluginHome") { |_context| show_plugin_home }
      dialog.add_action_callback("openStudio") { |_context| UI.openURL(STUDIO_URL) }
      dialog.add_action_callback("openExternalUrl") do |_context, url|
        open_external_url(url.to_s)
      end
      register_native_callbacks(dialog)
      dialog.add_action_callback("captureRemoteViewport") do |_context, nonce|
        capture_remote_viewport(nonce.to_s)
      end
      dialog.add_action_callback("remoteBridgeReady") do |_context, nonce|
        remote_bridge_ready(nonce.to_s)
      end
    end

    def open_external_url(url)
      uri = URI.parse(url)
      raise "Liên kết ảnh không hợp lệ." unless uri.is_a?(URI::HTTP) && uri.scheme == "https" && uri.host

      UI.openURL(uri.to_s)
    rescue StandardError => e
      emit_error(e, "Không mở được liên kết")
    end

    def plugin_home_path
      File.join(__dir__, "ui", "index.html")
    end

    def show_plugin_home
      stop_remote_bridge
      @dialog.set_file(plugin_home_path)
    end

    def open_studio_catalog
      @dialog.set_url(remote_studio_url)
      start_remote_bridge
    end

    def open_studio_tool(code)
      safe_code = code.to_s.gsub(/[^a-zA-Z0-9_-]/, "")
      raise "Mã công cụ không hợp lệ." if safe_code.empty?

      query = URI.encode_www_form(host: "sketchup", plugin_version: VERSION, source: "sketchup_plugin")
      @dialog.set_url("#{STUDIO_URL}tools/#{safe_code}?#{query}")
      start_remote_bridge
    rescue StandardError => e
      emit_error(e, "Không mở được công cụ")
    end

    def bootstrap
      emit(
        "bootstrap",
        version: VERSION,
        platform: Sketchup.platform.to_s,
        sketchupVersion: Sketchup.version.to_s,
        mode: "studio_host",
        studioUrl: STUDIO_URL,
        authBridge: false,
        aspectRatio: current_aspect_ratio,
        fieldOfView: stored_field_of_view
      )
      refresh_scenes
      set_aspect_ratio(current_aspect_ratio)
      set_field_of_view(stored_field_of_view)
      UI.start_timer(0.2, false) { refresh_scene_previews }
    rescue StandardError => e
      emit_error(e)
    end

    def parse_payload(payload)
      return payload if payload.is_a?(Hash)
      return {} if payload.nil? || payload.to_s.empty?

      JSON.parse(payload.to_s)
    rescue JSON::ParserError
      {}
    end

    def refresh_scenes
      pages = active_model.pages
      scenes = pages.to_a.each_with_index.map do |page, index|
        { index: index, name: page.name.to_s }
      end
      emit("scenes", scenes: scenes, activeIndex: selected_scene_index)
    rescue StandardError => e
      emit_error(e, "Không đọc được danh sách Scene")
    end

    def refresh_scene_previews
      return if @scene_preview_busy

      pages = active_model.pages.to_a
      if pages.empty?
        emit("scenePreviewsDone", count: 0)
        return
      end

      @scene_preview_busy = true
      @preview_generation = @preview_generation.to_i + 1
      generation = @preview_generation
      @preview_state = {
        pages: pages,
        index: 0,
        original_page: active_model.pages.selected_page,
        original_camera: active_model.active_view.camera
      }
      emit("scenePreviewsStarted", count: pages.length)
      capture_next_scene_preview(generation)
    rescue StandardError => e
      @scene_preview_busy = false
      emit_error(e, "Không tạo được preview Scene")
    end

    def capture_next_scene_preview(generation)
      return unless @scene_preview_busy && generation == @preview_generation

      state = @preview_state
      if state[:index] >= state[:pages].length
        finish_scene_previews(generation)
        return
      end

      index = state[:index]
      page = state[:pages][index]
      model = active_model
      model.pages.selected_page = page
      model.active_view.refresh

      UI.start_timer(0.3, false) do
        begin
          next unless @scene_preview_busy && generation == @preview_generation

          path = File.join(Dir.tmpdir, "nhachill_scene_preview_#{index}.png")
          model.active_view.write_image(
            filename: path,
            width: 320,
            height: 200,
            antialias: true,
            transparent: false
          )
          emit(
            "scenePreview",
            index: index,
            imageBase64: Base64.strict_encode64(File.binread(path)),
            mimeType: "image/png"
          )
          state[:index] += 1
          capture_next_scene_preview(generation)
        rescue StandardError => e
          finish_scene_previews(generation)
          emit_error(e, "Không tạo được preview Scene")
        end
      end
    end

    def finish_scene_previews(generation)
      return unless generation == @preview_generation

      state = @preview_state || {}
      model = active_model
      if state[:original_page]
        model.pages.selected_page = state[:original_page]
      elsif state[:original_camera]
        model.active_view.camera = state[:original_camera]
      end
      apply_aspect_to_view
      model.active_view.refresh
      count = state.fetch(:pages, []).length
      @scene_preview_busy = false
      @preview_state = nil
      refresh_scenes
      emit("scenePreviewsDone", count: count)
    rescue StandardError => e
      @scene_preview_busy = false
      emit_error(e, "Không khôi phục được góc nhìn")
    end

    def select_scene(index)
      page = active_model.pages.to_a[index]
      raise "Scene không còn tồn tại." unless page

      active_model.pages.selected_page = page
      apply_aspect_to_view
      active_model.active_view.refresh
      clear_capture
      emit("sceneSelected", index: index, name: page.name.to_s)
    rescue StandardError => e
      emit_error(e, "Không mở được Scene")
    end

    def selected_scene_index
      pages = active_model.pages
      selected = pages.selected_page
      selected ? pages.to_a.index(selected) : nil
    end

    def set_aspect_ratio(ratio)
      ratio = "16:9" unless ASPECT_RATIOS.key?(ratio)
      @aspect_ratio = ratio
      Sketchup.write_default(PREFERENCES_KEY, "aspect_ratio", ratio)
      apply_aspect_to_view
      clear_capture
      emit("aspectRatio", value: ratio)
    rescue StandardError => e
      emit_error(e, "Không đổi được tỷ lệ khung hình")
    end

    def current_aspect_ratio
      value = @aspect_ratio || Sketchup.read_default(PREFERENCES_KEY, "aspect_ratio", "16:9").to_s
      ASPECT_RATIOS.key?(value) ? value : "16:9"
    end

    def apply_aspect_to_view
      camera = active_model.active_view.camera
      camera.aspect_ratio = ASPECT_RATIOS.fetch(current_aspect_ratio).first
      active_model.active_view.camera = camera
    end

    def stored_field_of_view
      value = Sketchup.read_default(PREFERENCES_KEY, "field_of_view", current_camera_fov).to_f
      [[value, 20.0].max, 90.0].min
    end

    def current_camera_fov
      value = active_model.active_view.camera.fov.to_f
      value.between?(10.0, 120.0) ? value : 35.0
    rescue StandardError
      35.0
    end

    def set_field_of_view(value)
      value = [[value.to_f, 20.0].max, 90.0].min
      camera = active_model.active_view.camera
      camera.perspective = true unless camera.perspective?
      camera.fov = value
      active_model.active_view.camera = camera
      active_model.active_view.refresh
      @field_of_view = value
      Sketchup.write_default(PREFERENCES_KEY, "field_of_view", value)
      clear_capture
      emit("fieldOfView", value: value.round(1))
    rescue StandardError => e
      emit_error(e, "Không chỉnh được Field of View")
    end

    def capture_view(options = {}, defer = false)
      set_aspect_ratio(options["aspectRatio"].to_s) if options["aspectRatio"]
      set_field_of_view(options["fieldOfView"].to_f) if options["fieldOfView"]

      if defer
        @capture_generation = @capture_generation.to_i + 1
        generation = @capture_generation
        active_model.active_view.invalidate
        active_model.active_view.refresh
        UI.start_timer(0.2, false) do
          capture_view_now if generation == @capture_generation
        end
        return
      end

      capture_view_now
    rescue StandardError => e
      emit_error(e, "Không chụp được góc nhìn")
    end

    def capture_view_now
      ratio = current_aspect_ratio
      _aspect, width, height = ASPECT_RATIOS.fetch(ratio)
      path = File.join(Dir.tmpdir, "nhachill_studio_capture.png")
      view = active_model.active_view
      view.write_image(
        filename: path,
        width: width,
        height: height,
        antialias: true,
        transparent: false
      )

      @capture_path = path
      @capture_data = Base64.strict_encode64(File.binread(path))
      @last_result_data = nil
      emit(
        "capture",
        imageBase64: @capture_data,
        mimeType: "image/png",
        width: width,
        height: height,
        aspectRatio: ratio,
        sceneIndex: selected_scene_index
      )
    end

    def submit_mock_render(options)
      capture_view_now unless @capture_data
      @mock_generation = @mock_generation.to_i + 1
      generation = @mock_generation
      job_id = "demo-#{Time.now.to_i}-#{generation}"

      emit("job", id: job_id, status: "queued", progress: 5, mock: true)
      UI.start_timer(0.45, false) do
        emit("job", id: job_id, status: "processing", progress: 48, mock: true) if generation == @mock_generation
      end
      UI.start_timer(1.15, false) do
        next unless generation == @mock_generation

        @last_result_data = @capture_data
        emit(
          "job",
          id: job_id,
          status: "completed",
          progress: 100,
          mock: true,
          imageBase64: @last_result_data,
          mimeType: "image/png",
          settings: options
        )
      end
    rescue StandardError => e
      emit_error(e, "Không chạy được render demo")
    end

    def save_image
      image_data = @last_result_data || @capture_data
      raise "Chưa có ảnh để lưu." unless image_data

      default_name = "Nhachill_Studio_#{Time.now.strftime('%Y%m%d_%H%M%S')}.png"
      path = UI.savepanel("Lưu ảnh Nhachill Studio", "", default_name)
      return unless path

      path += ".png" unless File.extname(path).downcase == ".png"
      File.binwrite(path, Base64.strict_decode64(image_data))
      emit("saved", path: path)
    rescue StandardError => e
      emit_error(e, "Không lưu được ảnh")
    end

    def clear_capture
      @capture_path = nil
      @capture_data = nil
      @last_result_data = nil
    end

    def active_model
      model = Sketchup.active_model
      raise "Không có model SketchUp đang mở." unless model

      model
    end

    def emit(name, payload = {})
      return unless @dialog

      script = "window.NhachillStudio && window.NhachillStudio.receive(#{JSON.generate(name)}, #{JSON.generate(payload)})"
      @dialog.execute_script(script)
    end

    def emit_error(error, prefix = nil)
      message = [prefix, error.message].compact.join(": ")
      emit("error", message: message)
    end

    unless file_loaded?(__FILE__)
      command = UI::Command.new("Nhachill Studio") { show_dialog }
      command.tooltip = "Nhachill Studio"
      command.status_bar_text = "Mở trợ lý thiết kế Nhachill"

      icon = File.join(__dir__, "icons", "nhachill_studio.svg")
      if File.exist?(icon)
        command.small_icon = icon
        command.large_icon = icon
      end

      UI.menu("Extensions").add_item(command)
      toolbar = UI::Toolbar.new("Nhachill Studio")
      toolbar.add_item(command)
      toolbar.show

      file_loaded(__FILE__)
    end
  end
end
