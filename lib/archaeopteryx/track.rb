require 'archaeopteryx/duration_calculator'
require 'archaeopteryx/notifier'

module Archaeopteryx
  class Track
    attr_accessor :channel

    def initialize(channel)
      self.channel = channel
    end

    def generate(bar)
      clip, enable_probability, bar_offset, length_scale = bars[bar]

      return [] unless clip

      notes = clip.rythm_sequences_for(bar_offset, bar).flat_map do |rythm_sequence|
        rythm_sequence.generate(enable_probability, channel, length_scale)
      end
      release_before_same_pitch(notes, bar)
    end

    def play(bar, clip, enable_probability, bar_offset = 0, length: 1)
      bars[bar] = [clip, enable_probability, bar_offset, length]
    end

    def reset
      @bars = {}
    end

    private

    attr_accessor :notifiers

    def release_before_same_pitch(notes, bar)
      long_notes = notes.select { |note| note.duration > duration_calculator.sixteenth.round }
      return notes if long_notes.empty?

      hits = notes + first_notes_after(bar, long_notes.map(&:off_timestamp).max)
      long_notes.each do |note|
        next_hit = next_hit_of_same_pitch(note, hits)
        note.off_timestamp = [note.off_timestamp, next_hit - duration_calculator.tick.round].min if next_hit
      end
      notes
    end

    def next_hit_of_same_pitch(note, hits)
      hits.select { |hit| hit.pitch == note.pitch && hit.on_timestamp > note.on_timestamp }.map(&:on_timestamp).min
    end

    def first_notes_after(bar, latest_release)
      (1..bars_reached_by(latest_release)).flat_map do |bars_ahead|
        clip, _enable_probability, bar_offset = bars[bar + bars_ahead]
        clip ? clip.rythm_sequences_for(bar_offset).flat_map { |sequence| sequence.first_notes(bars_ahead) } : []
      end
    end

    def bars_reached_by(timestamp)
      (timestamp / (duration_calculator.sixteenth * DurationCalculator::STEPS_PER_BAR)).ceil
    end

    def duration_calculator
      @duration_calculator ||= DurationCalculator.new(Application.config.bpm)
    end

    def bars
      @bars ||= {}
    end
  end
end
