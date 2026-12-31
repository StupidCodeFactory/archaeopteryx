require 'archaeopteryx/track'
require 'observer'
module Archaeopteryx
  class Instrument
    include Archaeopteryx::Registrable

    attr_reader :name

    def initialize(name, channel, output: nil, &block)
      self.name        = name
      self.channel     = channel
      self.block       = block
      self.destination = RCoreMidi::Destination.named(output) if output
    end

    def generate_bar(bar)
      track.generate(bar).each { |note| note.destination = destination }
    end

    def log(msg)
      Archaeopteryx::Application.config.logger.info msg
    end

    def play(bar, clip_name, enable_probability = false, length: 1)
      raise ArgumentError, "length: must be a positive number, got #{length.inspect}" unless NoteLength.positive?(length)

      clp = clip(clip_name)
      clp.add_observer(self)
      if bar.is_a? Range
        bar.each do |bar_index|
          track.play(bar_index, clp, enable_probability, bar_index - bar.min, length: length)
        end
      else
        track.play(bar, clp, enable_probability, length: length)
      end
    end

    def load
      instance_eval(&block)
    end

    def update(_reloaded_clip)
      track.reset
      load
    end

    private

    attr_accessor :channel, :file, :block, :destination
    attr_writer :tracks, :name

    def track
      @track ||= Track.new(channel)
    end

    def clip(name)
      raise ArgumentError, "Clip #{name} not found." unless c = Clip[name]

      c
    end
  end
end
