require 'spec_helper'
require 'archaeopteryx/cli'
require 'tmpdir'

RSpec.describe Archaeopteryx::Application do
  let(:fixtures_root) { Archaeopteryx::AppPathname.new(File.join('spec', 'fixtures')) }

  describe '.load_clips!' do
    before { allow(described_class).to receive(:root).and_return(fixtures_root) }

    it 'registers the clips found in the clips directory' do
      described_class.load_clips!

      expect(Archaeopteryx::Clip[:drum]).to be_an_instance_of(Archaeopteryx::Clip)
    end
  end

  describe '.load_instruments!' do
    before do
      allow(described_class).to receive(:root).and_return(fixtures_root)
      described_class.load_clips!
    end

    it 'registers the instruments found in the instruments directory' do
      described_class.load_instruments!

      expect(Archaeopteryx::Instrument[:drum]).to be_an_instance_of(Archaeopteryx::Instrument)
    end
  end

  describe '#run' do
    let(:client) { spy(Archaeopteryx::Client) }

    around do |example|
      Dir.mktmpdir do |dir|
        @app_root = Archaeopteryx::AppPathname.new(dir)
        @app_root.pid_dir.mkpath
        @app_root.log_file.dirname.mkpath
        example.run
      end
    end

    before do
      allow(described_class).to receive(:root).and_return(@app_root)
      allow(Process).to receive(:daemon)
      allow(Process).to receive(:setproctitle)
      allow(subject).to receive_messages(
        redirect_output: nil, client: client, midi_in: nil, midi_out: nil, trap: nil, wait_for_start: nil
      )
      allow(subject.config).to receive(:logger=)
    end

    it 'writes the pid file in daemon mode' do
      subject.run(daemon_mode: true)

      expect(@app_root.pid_file.read).to eq(Process.pid.to_s)
    end

    it 'connects the client to the live session' do
      subject.run(daemon_mode: true)

      expect(client).to have_received(:create_live)
    end
  end

  describe 'daemon files in a freshly generated application' do
    let(:client) { spy(Archaeopteryx::Client) }

    around do |example|
      Dir.mktmpdir do |dir|
        @app_root = Archaeopteryx::AppPathname.new(dir)
        example.run
      end
    end

    before do
      allow(described_class).to receive(:root).and_return(@app_root)
      allow(Process).to receive(:daemon)
      allow(Process).to receive(:setproctitle)
      allow(subject).to receive_messages(client: client, midi_in: nil, midi_out: nil, trap: nil, wait_for_start: nil)
      allow(subject.config).to receive(:logger=)
    end

    def run_daemon
      allow(subject).to receive(:redirect_output) { @app_root.log_file.dirname.mkpath }
      subject.run(daemon_mode: true)
    end

    def record_pid(pid)
      @app_root.pid_dir.mkpath
      @app_root.pid_file.write(pid.to_s)
    end

    def exited_pid
      Process.spawn('true').tap { |pid| Process.wait(pid) }
    end

    it 'creates tmp/pids to write the pid file' do
      run_daemon

      expect(@app_root.pid_file.read).to eq(Process.pid.to_s)
    end

    it 'replaces a pid file left by a process that has exited' do
      record_pid(exited_pid)

      run_daemon

      expect(@app_root.pid_file.read).to eq(Process.pid.to_s)
    end

    it 'refuses to start while the recorded process is running' do
      record_pid(1)

      expect { expect { run_daemon }.to raise_error(SystemExit) }.to output.to_stdout
      expect(@app_root.pid_file.read).to eq('1')
    end

    it 'creates the log file before redirecting output to it' do
      allow($stderr).to receive(:reopen)
      allow($stdout).to receive(:reopen)

      subject.send(:redirect_output)

      expect(@app_root.log_file).to exist
    end
  end
end
