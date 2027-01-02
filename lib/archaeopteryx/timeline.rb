module Archaeopteryx
  module Timeline
    class << self
      def reach(song_bar)
        @replayed_bars = replayed_bars + @last_bar - song_bar + 1 if @last_bar && song_bar < @last_bar
        @last_bar = song_bar
      end

      def running_bar(song_bar)
        song_bar + replayed_bars
      end

      def rewind
        @last_bar = nil
        @replayed_bars = 0
      end

      private

      def replayed_bars
        @replayed_bars ||= 0
      end
    end
  end
end
