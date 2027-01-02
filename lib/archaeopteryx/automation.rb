require 'archaeopteryx/ramp'
require 'archaeopteryx/registrable'
require 'archaeopteryx/song'

module Archaeopteryx
  class Automation
    include Registrable

    Lane = Data.define(:number, :channel)

    Move = Data.define(:lane, :place, :wanted_bars, :from, :to, :curve) do
      def bars = Song.bars_of(place, wanted_bars)
      def covers?(bar) = bars.cover?(bar)

      def points(bar)
        return [[0, to]] if from == to

        Ramp.new(from, to, bars: bars.count, curve:).points(bar - bars.begin)
      end
    end

    class Scene
      attr_reader :moves

      def initialize(&definition)
        @lanes = {}
        @moves = []
        instance_eval(&definition)
      end

      def lane(name, cc:, channel:)
        ControlChange.validate!(cc, channel)
        @lanes[name] = Lane.new(number: cc, channel:)
      end

      def move(lane_name, place, value = nil, curve: 1, bars: nil, **ramp)
        from, to = ends_of(value || ramp)
        @moves << Move.new(lane: lane_named(lane_name), place:, wanted_bars: bars, from:, to:, curve:)
      end

      private

      def lane_named(name)
        @lanes.fetch(name) { raise ArgumentError, "#{name.inspect} is not a lane (#{@lanes.keys.join(', ')})" }
      end

      def ends_of(value)
        return [value, value] if value.is_a?(Numeric)
        return value.first if value.is_a?(Hash) && value.size == 1

        raise ArgumentError, "a move needs a value to hold or from => to, got #{value.inspect}"
      end
    end

    attr_reader :name

    def initialize(name, output: nil, &_definition)
      @name = name
      @output = output
    end

    def load(&definition)
      redefine(name, output: @output, &definition)
    end

    def redefine(_name, output: nil, &definition)
      scene = Scene.new(&definition)
      destination = output && RCoreMidi::Destination.named(output)
      @scene = scene
      @output = output
      @destination = destination
    end

    def generate_bar(bar)
      return [] unless @scene

      moves_in(bar).flat_map { |move| events_of(move, bar) }.each { |event| event.destination = @destination }
    end

    private

    def moves_in(bar)
      @scene.moves.select { |move| move.covers?(bar) }.to_h { |move| [move.lane, move] }.values
    end

    def events_of(move, bar)
      ControlLane.new(move.lane.number, move.points(bar)).generate(false, move.lane.channel)
    end
  end
end
