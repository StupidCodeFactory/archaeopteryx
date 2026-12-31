require 'spec_helper'
require 'archaeopteryx/cli'
require 'tmpdir'

RSpec.describe Archaeopteryx::Commands::Generate do
  around do |example|
    Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
  end

  describe 'clip' do
    it 'writes a clip registered under the given name' do
      expect { Archaeopteryx::CLI.start(%w[generate clip drum]) }.to output.to_stdout

      expect(File.read(File.join('clips', 'drum.rb'))).to include('Archaeopteryx::Clip.register :drum do')
    end
  end

  describe 'instrument' do
    let(:instrument_file) { File.read(File.join('instruments', 'bass.rb')) }

    it 'writes an instrument registered under the given name on the given channel' do
      expect { Archaeopteryx::CLI.start(%w[generate instrument bass --midi-channel 3]) }.to output.to_stdout

      expect(instrument_file).to include('Archaeopteryx::Instrument.register :bass, 3 do')
    end

    it 'defaults to MIDI channel 0' do
      expect { Archaeopteryx::CLI.start(%w[generate instrument bass]) }.to output.to_stdout

      expect(instrument_file).to include('Archaeopteryx::Instrument.register :bass, 0 do')
    end

    it 'shows how to play a clip' do
      expect { Archaeopteryx::CLI.start(%w[generate instrument bass]) }.to output.to_stdout

      expect(instrument_file).to include('play 1..4, :')
    end
  end
end
