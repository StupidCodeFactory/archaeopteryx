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
          scheduled_track.play(bar_index, clp, enable_probability, bar_index - bar.min, length: length)
        end
      else
        scheduled_track.play(bar, clp, enable_probability, length: length)
      end
    end

    def load(&definition)
      apply(channel, destination, definition || block)
    end

    def redefine(_name, channel, output: nil, &definition)
      apply(channel, output && RCoreMidi::Destination.named(output), definition)
    end

    def update(_reloaded_clip)
      load
    end

    private

    attr_accessor :channel, :file, :block, :destination, :staged_track
    attr_writer :tracks, :name, :track

    def track
      @track ||= Track.new(channel)
    end

    def scheduled_track
      staged_track || track
    end

    def apply(channel, destination, definition)
      self.track       = schedule(Track.new(channel), definition)
      self.channel     = channel
      self.destination = destination
      self.block       = definition
    end

    def schedule(new_track, definition)
      self.staged_track = new_track
      instance_eval(&definition)
      new_track
    ensure
      self.staged_track = nil
    end

    def clip(name)
      raise ArgumentError, "Clip #{name} not found." unless c = Clip[name]

      c
    end
  end
end
