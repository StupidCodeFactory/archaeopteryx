require 'musicalism'

module Archaeopteryx
  class Note
    attr_accessor :note, :velocity, :channel, :status_byte, :on_timestamp, :off_timestamp, :destination
    private :note=, :velocity=, :channel=, :status_byte=, :on_timestamp=

    NOTE_ON  = 0x90
    NOTE_OFF = 0x80
    DEFAULT_VELOCITY = 90

    def initialize(name, on_timestamp = nil, off_timestamp = nil, channel = 0, velocity = DEFAULT_VELOCITY)
      validate!(name)
      self.note          = Musicalism::Note.new(name[0..-2], name[-1].to_i)
      self.velocity      = velocity
      self.channel       = channel
      self.on_timestamp  = on_timestamp
      self.off_timestamp = off_timestamp
    end

    def pitch
      note.to_midi
    end

    def duration
      off_timestamp - on_timestamp
    end

    def on
      [channel | NOTE_ON, note.to_midi, velocity]
    end

    def off
      [channel | NOTE_OFF, note.to_midi, 0]
    end

    def nudge(velocity:, nanoseconds:)
      shift = [nanoseconds, [-on_timestamp, 0].min].max
      self.velocity = (self.velocity + velocity).round.clamp(1, 127)
      self.on_timestamp = on_timestamp + shift
      self.off_timestamp = off_timestamp + shift
    end

    def scale_velocity(factor)
      self.velocity = (velocity * factor).round.clamp(1, 127)
    end

    def ==(other)
      !!(note == other.note && velocity == other.velocity)
    end

    private
    attr_writer :note, :velocity, :at_offset, :status_byte

    def validate!(name)
      return true if name.match(/^[A-G]{1}([#b]{0,2})[0-7]{1}$/)
      raise InvalidNotName.new("#{name.to_s} is not a valid note name")
    end
  end
end
