require 'archaeopteryx/duration_calculator'
require 'archaeopteryx/note_length'
require 'archaeopteryx/probability_generator'
require 'archaeopteryx/step_grid'

module Archaeopteryx
  class RythmSequence
    attr_reader :pitches, :probabilities

    def initialize(pitch, beat_resolution, probabilities, velocities = nil, length: nil, gate: nil, swing: 0, shift: 0)
      self.pitches       = Array(pitch)
      self.step_grid     = StepGrid.new(beat_resolution, swing: swing, shift: shift)
      self.probabilities = probabilities
      self.velocities    = velocities
      self.note_length   = NoteLength.new(length: length, gate: gate, default: [1, step_grid.step_size].min)
    end

    def generate(enable_probability, channel, length_scale = 1)
      steps = steps_played(enable_probability)
      steps.zip(steps.drop(1)).flat_map do |step, next_step|
        sixteenths = note_length.sixteenths(step, gap_between(step, next_step), length_scale)
        notes_at(step_grid.position(step), sixteenths, channel, velocity_at(step))
      end
    end

    def first_notes(bars_ahead)
      return [] unless first_possible_step

      notes_at(step_grid.position(first_possible_step) + (bars_ahead * DurationCalculator::STEPS_PER_BAR))
    end

    private

    attr_writer :pitches, :probabilities
    attr_accessor :step_grid, :velocities, :note_length

    def steps_played(enable_probability)
      probabilities.each_index.select do |step|
        probability_generator[enable_probability].play?(probabilities[step])
      end
    end

    def notes_at(position, sixteenths = 1, channel = 0, velocity = Note::DEFAULT_VELOCITY)
      timestamps = duration_calculator.timestamps_for(position, sixteenths)
      pitches.map { |pitch| Note.new(pitch, *timestamps, channel, velocity) }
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

    def velocity_at(step)
      velocities ? velocities[step % velocities.size] : Note::DEFAULT_VELOCITY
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
