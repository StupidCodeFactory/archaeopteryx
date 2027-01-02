require 'archaeopteryx/control_lane'

module Archaeopteryx
  class Ramp
    STEPS_PER_BAR = DurationCalculator::STEPS_PER_BAR

    def initialize(from, to, bars:, curve: 1)
      raise ArgumentError, "a ramp needs a whole number of bars, got #{bars.inspect}" unless bars.is_a?(Integer) && bars.positive?
      raise ArgumentError, "curve: must be a positive number, got #{curve.inspect}" unless NoteLength.positive?(curve)

      @from = from
      @to = to
      @bars = bars
      @curve = curve
    end

    def points(bar_offset)
      ControlLane.without_repeats(Array.new(STEPS_PER_BAR) { |step| [step, value_at((bar_offset * STEPS_PER_BAR) + step)] })
    end

    private

    def value_at(step)
      @from + ((@to - @from) * ((step / last_step.to_f)**@curve))
    end

    def last_step
      (@bars * STEPS_PER_BAR) - 1
    end
  end
end
