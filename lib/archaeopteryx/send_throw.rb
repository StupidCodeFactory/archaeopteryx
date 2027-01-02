require 'archaeopteryx/control_lane'

module Archaeopteryx
  class SendThrow
    ONE_TICK = Rational(1, DurationCalculator::TICKS_PER_STEP)
    LATEST_CLOSE = DurationCalculator::STEPS_PER_BAR - (2 * ONE_TICK)

    def initialize(steps, value:, closed:, hold:)
      raise ArgumentError, "hold: must be a positive number of 16ths, got #{hold.inspect}" unless NoteLength.positive?(hold)

      @steps = steps.sort
      @value = value
      @closed = closed
      @hold = hold
    end

    def points
      (openings + closings).sort_by(&:first)
    end

    private

    def openings
      @steps.map { |step| [[step - ONE_TICK, 0].max, @value] }
    end

    def closings
      @steps.reject { |step| thrown_again?(step) }.map { |step| [[step + @hold, LATEST_CLOSE].min, @closed] }
    end

    def thrown_again?(step)
      @steps.any? { |other| other > step && other <= step + @hold }
    end
  end
end
