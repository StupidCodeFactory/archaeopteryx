module Archaeopteryx
  module Song
    FIRST_BAR = 1

    Section = Data.define(:name, :bars) do
      def endless? = bars.end.nil?
      def size = endless? ? nil : bars.count

      def slice(wanted)
        return bars if wanted.nil?

        first = bars.begin + wanted.begin.to_i - 1
        last = wanted.end ? bars.begin + wanted.end - 1 : bars.end
        raise ArgumentError, "#{name} lasts #{size || 'any number of'} bars, got bars: #{wanted}" unless holds?(first, last)

        first..last
      end

      private

      def holds?(first, last)
        bars.cover?(first) && (last.nil? || (last >= first && bars.cover?(last)))
      end
    end

    Position = Data.define(:current, :song_bar) do
      def section = current.name
      def bar = song_bar - current.bars.begin + 1
      def bars = current.size
      def in?(name) = section == name
      def first_bar? = bar == 1
      def last_bar? = bar == bars
      def progress = bars.nil? || bars == 1 ? 0.0 : (bar - 1) / (bars - 1.0)
    end

    class Arrangement
      attr_reader :sections

      def initialize(&definition)
        @sections = []
        instance_eval(&definition)
      end

      def section(name, bars = nil)
        refuse_misplaced(name)
        unless bars.nil? || (bars.is_a?(Integer) && bars.positive?)
          raise ArgumentError, "section #{name} needs a whole number of bars, got #{bars.inspect}"
        end

        @sections << Section.new(name:, bars: next_bar..(bars && (next_bar + bars - 1)))
      end

      private

      def next_bar
        sections.empty? ? FIRST_BAR : sections.last.bars.end + 1
      end

      def refuse_misplaced(name)
        raise ArgumentError, "the song already has a section #{name}" if sections.any? { |section| section.name == name }
        return unless sections.last&.endless?

        raise ArgumentError, "section #{sections.last.name} has no end, so #{name} cannot follow it"
      end
    end

    class << self
      def arrange(&definition)
        previous = sections
        @sections = Arrangement.new(&definition).sections
        place_instruments
      rescue StandardError
        @sections = previous
        place_instruments
        raise
      end

      def forget
        @sections = nil
      end

      def bars_of(place, wanted = nil)
        case place
        when Symbol then named(place).slice(wanted)
        when Integer then place..place
        else place
        end
      end

      def at(song_bar)
        Position.new(current: section_at(song_bar), song_bar:)
      end

      private

      def sections
        @sections ||= [Section.new(name: :song, bars: FIRST_BAR..)]
      end

      def place_instruments
        Instrument.all.each(&:load)
      end

      def named(name)
        sections.find { |section| section.name == name } ||
          raise(ArgumentError, "#{name.inspect} is not a section (#{sections.map(&:name).join(', ')})")
      end

      def section_at(song_bar)
        sections.find { |section| section.bars.cover?(song_bar) } ||
          Section.new(name: :finished, bars: (sections.last.bars.end.to_i + 1)..)
      end
    end
  end
end
