require 'observer'
require 'musicalism'
require 'archaeopteryx/humanization'
require 'archaeopteryx/notifier'
require 'archaeopteryx/send_throw'
require 'archaeopteryx/song'
require 'archaeopteryx/sweep'

module Archaeopteryx
  class Clip
    include Observable
    include Archaeopteryx::Registrable

    CHORD_ON_FIRST_STEP = ([1] + [0] * 15).freeze
    DEFINITION = %i[@rythm_sequences @bars @followed_journey @arranged_lines @humanization @key].freeze
    MISSING_KEY_MESSAGE = "set the clip key first, e.g. key 'C major'".freeze

    attr_reader :rythm_sequences, :name, :notifier

    def initialize(name)
      self.name = name
      forget_definition
    end

    def key(name = nil)
      return @key if name.nil?

      @key = Musicalism::Key.coerce(name)
    end

    def note(pitch_or_degree, beat_resolution, probabilities, velocity: nil, length: nil, gate: nil, **feel)
      rythm_sequences << RythmSequence.new(pitch_name(pitch_or_degree), beat_resolution, probabilities, velocity,
                                           length: length, gate: gate, **feel)
    end

    def chord(chord_or_numeral, beat_resolution, probabilities, inversion: 0, velocity: nil, length: nil, gate: nil,
              **feel)
      chord = musicalism_chord(chord_or_numeral, inversion)
      rythm_sequences << RythmSequence.new(pitch_names(chord), beat_resolution, probabilities, velocity,
                                           length: length, gate: gate, **feel)
    end

    def modulate(to:, via: nil, beat_resolution: 16, rhythm: CHORD_ON_FIRST_STEP, voice_leading: true)
      self.bars = current_key.modulate_to(to, via: via, voice_leading: voice_leading).map do |chord|
        [RythmSequence.new(pitch_names(chord), beat_resolution, rhythm)]
      end
    end

    def cc(number, values, **options)
      rythm_sequences << ControlLane.stepped(number, values, **options)
    end

    def ramp(from, to, steps = DurationCalculator::STEPS_PER_BAR)
      Array.new(steps) { |step| from + ((to - from) * step / [steps - 1.0, 1.0].max) }
    end

    def sweep(number, **options)
      rythm_sequences << Sweep.new(number, **options)
    end

    def throw_send(number, steps:, value: 127, closed: 0, hold: 2, channel: nil)
      rythm_sequences << ControlLane.new(number, SendThrow.new(steps, value:, closed:, hold:).points, channel:)
    end

    def humanize(**options)
      self.humanization = Humanization.new(**options)
    end

    def humanized(notes)
      humanization ? humanization.apply(notes) : notes
    end

    def follow(journey_name, &block)
      self.followed_journey = [journey_name, block]
    end

    def each_bar(&block)
      self.arranged_lines = block
    end

    def rythm_sequences_for(bar_offset, song_bar = nil)
      sequences_of_the_bar = journey_sequences_for(song_bar) + arranged_sequences_for(song_bar)
      fixed_sequences_for(bar_offset, song_bar) + bound_to_bar(sequences_of_the_bar, bar_offset, song_bar)
    end

    def fixed_sequences_for(bar_offset, song_bar = nil)
      fixed_sequences = bars.empty? ? rythm_sequences : rythm_sequences + bars[bar_offset % bars.size]
      bound_to_bar(fixed_sequences, bar_offset, song_bar)
    end

    def load(&block)
      keep_definition_on_failure do
        forget_definition
        instance_eval(&block)
      end
      changed
      notify_observers(self)
    end

    private

    attr_accessor :generator, :block, :bars, :followed_journey, :arranged_lines, :humanization
    attr_writer :rythm_sequences, :name, :notifier

    def keep_definition_on_failure
      previous = DEFINITION.to_h { |variable| [variable, instance_variable_get(variable)] }
      yield
    rescue ScriptError, StandardError
      previous.each { |variable, value| instance_variable_set(variable, value) }
      raise
    end

    def forget_definition
      self.rythm_sequences = []
      self.bars = []
      self.followed_journey = nil
      self.arranged_lines = nil
      self.humanization = nil
      @key = nil
    end

    def bound_to_bar(sequences, bar_offset, song_bar)
      sequences.map { |sequence| sequence.respond_to?(:at_bar) ? sequence.at_bar(bar_offset, song_bar) : sequence }
    end

    def journey_sequences_for(song_bar)
      return [] unless followed_journey && song_bar

      journey_name, block = followed_journey
      bar = journey(journey_name).bar(song_bar)
      sequences_played_in(bar.key) { instance_exec(bar.key, bar, &block) }
    end

    def arranged_sequences_for(song_bar)
      return [] unless arranged_lines && song_bar

      sequences_played_in(key) { instance_exec(Song.at(song_bar), &arranged_lines) }
    end

    def sequences_played_in(bar_key)
      fixed_sequences = rythm_sequences
      fixed_key = @key
      self.rythm_sequences = []
      @key = bar_key
      yield
      rythm_sequences
    ensure
      self.rythm_sequences = fixed_sequences
      @key = fixed_key
    end

    def journey(name)
      Journey[name] || raise(ArgumentError, "Journey #{name} not found.")
    end

    def current_key
      key || raise(ArgumentError, MISSING_KEY_MESSAGE)
    end

    def pitch_name(pitch_or_degree)
      pitch_or_degree.is_a?(Integer) ? note_name(current_key.note(pitch_or_degree)) : pitch_or_degree
    end

    def musicalism_chord(chord_or_numeral, inversion)
      return chord_or_numeral.inverse(inversion) if chord_or_numeral.is_a?(Musicalism::Chord)

      current_key.chord(chord_or_numeral, inversion: inversion)
    end

    def pitch_names(chord)
      chord.notes.map { |note| note_name(note) }
    end

    def note_name(note)
      "#{note.pitch}#{note.octave}"
    end

    def log(msg)
      Archaeopteryx::Application.config.logger.info msg
    end
  end
end
