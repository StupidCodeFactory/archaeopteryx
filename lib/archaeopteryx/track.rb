require 'archaeopteryx/duration_calculator'
require 'archaeopteryx/notifier'

module Archaeopteryx
  class Track
    ROUNDING_NANOSECONDS = 2

    attr_accessor :channel

    def initialize(channel)
      self.channel = channel
    end

    def generate(bar)
      clip, enable_probability, bar_offset, length_scale = bars[bar]

      return [] unless clip

      events = clip.rythm_sequences_for(bar_offset, bar).flat_map do |sequence|
        events_from(sequence, enable_probability, length_scale)
      end
      release_before_same_pitch(clip.humanized(events.grep(Note)), bar)
      events
    end

    def play(bar, clip, enable_probability, bar_offset = 0, length: 1)
      bars[bar] = [clip, enable_probability, bar_offset, length]
    end

    def reset
      @bars = {}
    end

    private

    attr_accessor :notifiers

    def events_from(sequence, enable_probability, length_scale)
      return sequence.generate(enable_probability, channel) if length_scale == 1

      sequence.generate(enable_probability, channel, length_scale)
    end

    def release_before_same_pitch(notes, bar)
      return if notes.empty?

      hits = notes + first_notes_after(bar, notes.map(&:off_timestamp).max)
      notes.each do |note|
        next_hit = next_hit_of_same_pitch(note, hits)
        note.off_timestamp = release_before(next_hit, note) if next_hit && runs_into?(next_hit, note)
      end
    end

    def runs_into?(next_hit, note)
      note.duration > duration_calculator.sixteenth.round || note.off_timestamp - next_hit > ROUNDING_NANOSECONDS
    end

    def release_before(next_hit, note)
      one_tick_before = next_hit - duration_calculator.tick.round
      halfway = (note.on_timestamp + next_hit) / 2
      [note.off_timestamp, [one_tick_before, halfway].max].min
    end

    def next_hit_of_same_pitch(note, hits)
      hits.select { |hit| hit.pitch == note.pitch && hit.on_timestamp > note.on_timestamp }.map(&:on_timestamp).min
    end

    def first_notes_after(bar, latest_release)
      (1..bars_reached_by(latest_release)).flat_map do |bars_ahead|
        clip, _enable_probability, bar_offset = bars[bar + bars_ahead]
        next [] unless clip

        fixed_lines = clip.fixed_sequences_for(bar_offset, bar + bars_ahead).grep(RythmSequence)
        fixed_lines.flat_map { |line| line.first_notes(bars_ahead) }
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
