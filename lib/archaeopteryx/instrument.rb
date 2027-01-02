require 'archaeopteryx/fade'
require 'archaeopteryx/song'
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

    def play(place, clip_name, enable_probability = false, length: 1, bars: nil, fade_in: 0, fade_out: 0, fade_floor: 0.7)
      raise ArgumentError, "length: must be a positive number, got #{length.inspect}" unless NoteLength.positive?(length)
      raise ArgumentError, 'bars: picks bars of a named section' if bars && !place.is_a?(Symbol)

      clp = clip(clip_name)
      clp.add_observer(self)
      song_bars = Song.bars_of(place, bars)
      fade = Fade.new(song_bars, fade_in:, fade_out:, floor: fade_floor)
      schedule_bars(song_bars, fade_in) do |bar, offset|
        scheduled_track.play(bar, clp, enable_probability, offset, length:, **loudness(fade, bar))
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

    def schedule_bars(song_bars, fade_in)
      first = song_bars.begin
      return song_bars.each { |bar| yield bar, bar - first } if song_bars.end

      (first...first + fade_in).each { |bar| yield bar, bar - first }
      yield (first + fade_in).., fade_in
    end

    def loudness(fade, bar)
      velocity = fade.at(bar.is_a?(Range) ? bar.begin : bar)
      velocity == 1 ? {} : { velocity: }
    end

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
