require 'archaeopteryx/duration_calculator'
require 'archaeopteryx/notifier'

module Archaeopteryx
  class Track
    Play = Data.define(:clip, :enable_probability, :bar_offset, :length, :velocity)

    ROUNDING_NANOSECONDS = 2

    attr_accessor :channel

    def initialize(channel)
      self.channel = channel
    end

    def generate(bar)
      play = play_on(bar)
      return [] unless play

      events = play.clip.rythm_sequences_for(play.bar_offset, bar).flat_map { |sequence| events_from(sequence, play) }
      notes = play.clip.humanized(events.grep(Note))
      notes.each { |note| note.scale_velocity(play.velocity) } unless play.velocity == 1
      release_before_same_pitch(notes, bar)
      events
    end

    def play(bar, clip, enable_probability, bar_offset = 0, length: 1, velocity: 1)
      play = Play.new(clip:, enable_probability:, bar_offset:, length:, velocity:)
      bar.is_a?(Range) ? endless_plays.unshift([bar, play]) : bars[bar] = play
    end

    def reset
      @bars = {}
      @endless_plays = []
    end

    private

    attr_accessor :notifiers

    def play_on(bar)
      return bars[bar] if bars.key?(bar)

      range, play = endless_plays.find { |endless_bars, _play| endless_bars.cover?(bar) }
      play&.with(bar_offset: play.bar_offset + bar - range.begin)
    end

    def events_from(sequence, play)
      return sequence.generate(play.enable_probability, channel) if play.length == 1

      sequence.generate(play.enable_probability, channel, play.length)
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
        play = play_on(bar + bars_ahead)
        next [] unless play

        fixed_lines = play.clip.fixed_sequences_for(play.bar_offset, bar + bars_ahead).grep(RythmSequence)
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

    def endless_plays
      @endless_plays ||= []
    end
  end
end
