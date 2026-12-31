module Archaeopteryx
  module Commands
    class Generate < Thor
      include Thor::Actions

      CLIP_TEMPLATE = 'clip.rb'
      INSTRUMENT_TEMPLATE = 'instrument.rb'

      def self.source_root
        File.expand_path('../templates', __FILE__)
      end

      desc 'clip', 'Generate boilerplate code to create a clip'
      long_desc <<-LONG_DESC
This generators assists you in creating a new clip file

Archaeopteryx::Clip defines rythmic and/or melodic patterns.
They can then be loaded into one or multiple instruments
LONG_DESC

      def clip(name)
        assign_name!(name)
        template "#{CLI::CLIPS_DIR}/#{CLIP_TEMPLATE}", "#{CLI::CLIPS_DIR}/#{name}.rb"
      end

      desc 'instrument NAME', 'Generate boilerplate code to create an instrument'
      method_option :midi_channel, type: :numeric, default: 0
      def instrument(name)
        assign_name!(name)
        template "#{CLI::INSTRUMENTS_DIR}/#{INSTRUMENT_TEMPLATE}", "#{CLI::INSTRUMENTS_DIR}/#{name}.rb"
      end

      private

      def name
        @name
      end

      def midi_channel
        options[:midi_channel]
      end

      def assign_name!(name)
        @name = name
      end
    end
  end
end
