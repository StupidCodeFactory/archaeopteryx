require 'archaeopteryx/control_change'
require 'archaeopteryx/duration_calculator'

module Archaeopteryx
  class ControlLane
    def self.stepped(number, values, resolution: DurationCalculator::STEPS_PER_BAR, channel: nil)
      grid = StepGrid.new(resolution)
      points = Array(values).each_with_index.filter_map { |value, step| [grid.position(step), value] if value }
      new(number, points, channel:)
    end

    def self.without_repeats(points)
      points.chunk_while { |(_, before), (_, after)| ControlChange.value(before) == ControlChange.value(after) }.map(&:first)
    end

    def initialize(number, points, channel: nil)
      ControlChange.validate!(number, channel)
      @number = number
      @points = points
      @channel = channel
    end

    def generate(_enable_probability, channel, _length_scale = 1)
      calculator = DurationCalculator.new(Application.config.bpm)
      @points.map do |position, value|
        ControlChange.new(@number, value, calculator.timestamps_for(position).first, @channel || channel)
      end
    end
  end
end
