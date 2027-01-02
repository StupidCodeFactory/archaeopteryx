require 'archaeopteryx/duration_calculator'
require 'archaeopteryx/groove'
require 'archaeopteryx/mutator'
require 'archaeopteryx/note_length'
require 'archaeopteryx/probability_generator'
require 'archaeopteryx/step_grid'
require 'archaeopteryx/timeline'

module Archaeopteryx
  class RythmSequence
    attr_reader :pitches, :probabilities

    def initialize(pitch, beat_resolution, probabilities, velocities = nil, length: nil, gate: nil, swing: 0, shift: 0,
                   groove: nil, evolve: nil)
      self.pitches       = Array(pitch)
      self.step_grid     = StepGrid.new(beat_resolution, swing: swing, shift: shift)
      self.probabilities = probabilities
      self.velocities    = velocities
      self.note_length   = NoteLength.new(length: length, gate: gate, default: [1, step_grid.step_size].min)
      self.sets_length   = !(length || gate).nil?
      self.groove        = groove
      self.mutator       = Mutator.new(probabilities, beat_resolution, **evolve) if evolve
      self.running_bar   = 1
    end

    def at_bar(_bar_offset, song_bar)
      return self unless song_bar && (groove || mutator)

      dup.tap { |sequence| sequence.play_as_of(Timeline.running_bar(song_bar)) }
    end

    def generate(enable_probability, channel, length_scale = 1)
      steps = steps_played(enable_probability)
      steps.zip(steps.drop(1)).flat_map do |step, next_step|
        feel = feel_at(step)
        notes_at(step_grid.position(step, feel), length_at(step, next_step, feel, length_scale), channel,
                 velocity_at(step, feel))
      end
    end

    def first_notes(bars_ahead)
      return [] unless first_possible_step

      notes_at(step_grid.position(first_possible_step) + (bars_ahead * DurationCalculator::STEPS_PER_BAR))
    end

    protected

    def play_as_of(bar)
      self.running_bar = bar
      self.probabilities = mutator.pattern_at(bar) if mutator
    end

    private

    attr_writer :pitches, :probabilities
    attr_accessor :step_grid, :velocities, :note_length, :sets_length, :groove, :mutator, :running_bar

    def feel_at(step)
      return Groove::STRAIGHT unless groove

      Groove.named(groove).at(running_bar - 1 + (step / step_grid.steps_per_bar.to_f))
    end

    def steps_played(enable_probability)
      probabilities.each_index.select do |step|
        probability_generator[enable_probability].play?(probabilities[step])
      end
    end

    def notes_at(position, sixteenths = 1, channel = 0, velocity = Note::DEFAULT_VELOCITY)
      timestamps = duration_calculator.timestamps_for(position, sixteenths)
      pitches.map { |pitch| Note.new(pitch, *timestamps, channel, velocity) }
    end

    def length_at(step, next_step, feel, scale)
      return note_length.sixteenths(step, gap_between(step, next_step), scale) if sets_length || !groove

      NoteLength.new(length: feel.length * step_grid.step_size).sixteenths(step, 1, scale)
    end

    def gap_between(step, next_step)
      ((next_step || first_step_of_next_round) - step) * step_grid.step_size
    end

    def first_step_of_next_round
      first_possible_step + [step_grid.steps_per_bar, probabilities.size].max
    end

    def first_possible_step
      probabilities.index(&:positive?)
    end

    def velocity_at(step, feel)
      velocity = velocities ? velocities[step % velocities.size] : Note::DEFAULT_VELOCITY
      groove ? (velocity * feel.velocity).round.clamp(1, 127) : velocity
    end

    def probability_generator
      @probability_generator ||= {
        false => ProbabilityGenerator.new,
        true => ProbabilityGenerator.new { SecureRandom.random_number }
      }
    end

    def duration_calculator
      @duration_calculator ||= DurationCalculator.new(Archaeopteryx::Application.config.bpm)
    end
  end
end
