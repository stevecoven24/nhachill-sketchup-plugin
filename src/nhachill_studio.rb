# frozen_string_literal: true

require "sketchup.rb"
require "extensions.rb"

module Nhachill
  module Studio
    unless const_defined?(:EXTENSION, false)
      EXTENSION = SketchupExtension.new(
        "Nhachill Studio",
        "nhachill_studio/main"
      )
      EXTENSION.description = "Trợ lý thiết kế Nhachill tích hợp trực tiếp trong SketchUp."
      EXTENSION.version = "0.6.1"
      EXTENSION.creator = "Nhachill"
      EXTENSION.copyright = "© 2026 Nhachill"

      Sketchup.register_extension(EXTENSION, true)
    end
  end
end
