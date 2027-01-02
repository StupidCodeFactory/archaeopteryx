require 'archaeopteryx/duration_calculator'

module Archaeopteryx
  class StepGrid
    SIXTEENTHS_PER_BAR = DurationCalculator::STEPS_PER_BAR
    FURTHEST_SHIFT = 2

    attr_reader :steps_per_bar, :step_size

    def initialize(steps_per_bar, swing: 0, shift: 0)
      refuse('the steps per bar must be a positive number', steps_per_bar) unless NoteLength.positive?(steps_per_bar)
      refuse('swing: must be a share of a step, from 0 up to but not including 1', swing) unless within?(0...1, swing)
      refuse("shift: must be within #{FURTHEST_SHIFT} 16ths", shift) unless within?(-FURTHEST_SHIFT..FURTHEST_SHIFT, shift)

      @steps_per_bar = steps_per_bar
      @step_size = Rational(SIXTEENTHS_PER_BAR, steps_per_bar)
      @swing = swing
      @shift = shift
    end

    def position(step, feel = Groove::STRAIGHT)
      swung_step = step + (step.odd? ? @swing + feel.swing : 0)
      pulled = (swung_step * step_size) + @shift + (feel.pull / DurationCalculator::TICKS_PER_STEP.to_f)
      [pulled, [@shift, 0].min].max
    end

    private

    def within?(range, value)
      value.is_a?(Numeric) && range.cover?(value)
    end

    def refuse(rule, value)
      raise ArgumentError, "#{rule}, got #{value.inspect}"
    end
  end
end
