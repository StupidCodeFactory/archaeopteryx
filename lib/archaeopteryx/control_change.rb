module Archaeopteryx
  class ControlChange
    STATUS = 0xB0
    CONTROLLERS = 0..127
    CHANNELS = 0..15
    VALUES = 0..127

    attr_reader :number, :channel, :on_timestamp
    attr_accessor :destination

    def self.validate!(number, channel)
      raise ArgumentError, "the controller must be from 0 to 127, got #{number.inspect}" unless CONTROLLERS.include?(number)
      return if channel.nil? || CHANNELS.include?(channel)

      raise ArgumentError, "the channel must be from 0 to 15, got #{channel.inspect}"
    end

    def self.value(number)
      number.round.clamp(VALUES)
    end

    def initialize(number, value, on_timestamp, channel)
      @number = number
      @value = self.class.value(value)
      @on_timestamp = on_timestamp
      @channel = channel
    end

    def on = [STATUS | channel, number, @value]
    def off = on
    def off_timestamp = on_timestamp
    def lane = [destination, channel, number]
  end
end
