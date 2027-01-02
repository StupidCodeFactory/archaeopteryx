module Archaeopteryx
  class NoteLength
    SHORTEST = 0.01
    LONGEST = 1024
    EITHER_MESSAGE = 'give a note either length: or gate:, not both'.freeze

    def self.positive?(value)
      value.is_a?(Numeric) && value.real? && value.positive? && value.finite?
    end

    def initialize(length: nil, gate: nil, default: 1)
      raise ArgumentError, EITHER_MESSAGE if length && gate

      self.gated = !gate.nil?
      self.lane = gate || length || default
      raise ArgumentError, invalid_message unless valid?(lane)
    end

    def sixteenths(step, gap, scale = 1)
      (value_at(lane, step) * (gated ? gap : 1) * scale).clamp(SHORTEST, LONGEST)
    end

    private

    attr_accessor :lane, :gated

    def value_at(value, step)
      case value
      when Numeric then value
      when :legato then 1
      when Array then value_at(value[step % value.size], step)
      when Range then Random.rand(value)
      else value.call(step)
      end
    end

    def valid?(value)
      case value
      when :legato then gated
      when Array then value.any? && value.all? { |step_value| valid?(step_value) }
      when Range then valid_range?(value)
      else self.class.positive?(value) || value.respond_to?(:call)
      end
    end

    def valid_range?(range)
      self.class.positive?(range.begin) && self.class.positive?(range.end) && range.cover?(range.begin)
    end

    def invalid_message
      accepted = 'a positive number, or a list, range or lambda of them'
      return "gate: must be #{accepted}, or :legato, got #{lane.inspect}" if gated

      "length: must be #{accepted}, got #{lane.inspect}"
    end
  end
end
