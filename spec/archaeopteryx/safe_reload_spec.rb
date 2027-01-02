require 'spec_helper'
require 'archaeopteryx/cli'
require 'tmpdir'

RSpec.describe 'Reloading files during a session' do
  subject(:application) { Archaeopteryx::Application.new }

  let(:logger) { instance_spy(Logger) }
  let(:watched) { {} }

  around do |example|
    Dir.mktmpdir do |dir|
      @root = Archaeopteryx::AppPathname.new(dir)
      example.run
    end
  end

  before do
    allow(Archaeopteryx::Application).to receive(:root).and_return(@root)
    allow(application.config).to receive(:logger).and_return(logger)
    allow(Listen).to receive(:to) { |*_dirs, **options, &block| watched.merge!(options:, block:) }
    application.send(:listeners)
  end

  after { registry(Archaeopteryx::Clip).delete(:reloaded) }

  def registry(type)
    type.instance_variable_get(:@registry)
  end

  def save(name, source)
    @root.join(name).tap { |file| file.write(source) }.to_s
  end

  def reload(*files)
    watched[:block].call(files, [], [])
  end

  def clip_source(pitch, extra = '')
    "Archaeopteryx::Clip.register(:reloaded) { note '#{pitch}', 16, [1]\n#{extra} }"
  end

  def pitches
    Archaeopteryx::Clip[:reloaded].rythm_sequences.flat_map(&:pitches)
  end

  it 'only watches Ruby files' do
    expect(watched[:options][:only]).to match('clips/bass.rb').and(satisfy { |pattern| !pattern.match?('clips/bass.rb~') })
  end

  it 'logs a file with a syntax error and still reloads the others' do
    reload(save('a.rb', 'def broken('), save('b.rb', clip_source('C4')))

    expect(pitches).to eq(%w[C4])
    expect(logger).to have_received(:error).with(/could not reload a\.rb: SyntaxError/)
  end

  it 'keeps playing the previous version of a clip that fails halfway' do
    reload(save('a.rb', clip_source('C4')))
    reload(save('a.rb', clip_source('D4', 'nope')))

    expect(pitches).to eq(%w[C4])
  end

  it 'loads files in name order' do
    reload(save('b.rb', clip_source('D4')), save('a.rb', clip_source('C4')))

    expect(pitches).to eq(%w[D4])
  end

  describe 'an instrument that fails while the session plays' do
    before do
      Archaeopteryx::Clip.register(:reloaded) { note 'C4', 16, [1] }
      Archaeopteryx::Clip.register(:broken) { follow(:nowhere) { |_key, _bar| } }
      Archaeopteryx::Instrument.register(:broken, 0) { play 900, :broken }
      Archaeopteryx::Instrument.register(:working, 0) { play 900, :reloaded }
    end

    after do
      registry(Archaeopteryx::Clip).delete(:broken)
      %i[broken working].each { |name| registry(Archaeopteryx::Instrument).delete(name) }
    end

    it 'is silent for that bar, and the others play' do
      expect(Archaeopteryx::Live.new.generate_beats(bar: 900)).to contain_exactly(have_attributes(pitch: 60))
      expect(logger).to have_received(:error).with(/broken is silent in bar 900: ArgumentError: Journey nowhere not found/)
    end
  end
end
