require 'archaeopteryx/duration_calculator'
require 'archaeopteryx/note_length'
require 'archaeopteryx/probability_generator'

module Archaeopteryx
  class RythmSequence
    attr_reader :pitches, :probabilities

    def initialize(pitch, beat_resolution, probabilities, velocities = nil, length: nil, gate: nil)
      self.pitches         = Array(pitch)
      self.beat_resolution = beat_resolution
      self.probabilities   = probabilities
      self.velocities      = velocities
      self.note_length     = NoteLength.new(length: length, gate: gate)
    end

    def generate(enable_probability, channel, length_scale = 1)
      steps = steps_played(enable_probability)
      steps.zip(steps.drop(1)).flat_map do |step, next_step|
        sixteenths = note_length.sixteenths(step, gap_between(step, next_step), length_scale)
        notes_at(step, sixteenths, channel, velocity_at(step))
      end
    end

    def first_notes(bars_ahead)
      return [] unless first_possible_step

      notes_at(first_possible_step + (bars_ahead * DurationCalculator::STEPS_PER_BAR))
    end

    private

    attr_writer :pitches, :probabilities
    attr_accessor :beat_resolution, :velocities, :note_length

    def steps_played(enable_probability)
      probabilities.each_index.select do |step|
        probability_generator[enable_probability].play?(probabilities[step])
      end
    end

    def notes_at(step, sixteenths = 1, channel = 0, velocity = Note::DEFAULT_VELOCITY)
      timestamps = duration_calculator.timestamps_for(step, sixteenths)
      pitches.map { |pitch| Note.new(pitch, *timestamps, channel, velocity) }
    end

    def gap_between(step, next_step)
      (next_step || first_step_of_next_round) - step
    end

    def first_step_of_next_round
      first_possible_step + [DurationCalculator::STEPS_PER_BAR, probabilities.size].max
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
