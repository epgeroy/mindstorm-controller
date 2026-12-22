# Run after make: ruby tests-sim/session.rb [path/to/joyev3]
# Linux, bubblewrap with unprivileged namespaces, cc + BlueZ headers, Ruby 3.
require 'fileutils'
require 'io/nonblock'
require 'json'
require 'socket'
require 'timeout'
require 'tmpdir'

CLI = File.expand_path(ARGV.fetch(0, File.join(__dir__, '../joyev3')))
LEFT = '02:00:00:00:AA:01'
RIGHT = '02:00:00:00:BB:02'
STOP = [0, 0, 0, 0]

def check(expected, actual)
  raise "expected #{expected.inspect}, got #{actual.inspect}" unless expected == actual
end

def device(root, number, product, mac, side)
  id = "#{root}/sys/class/input/event#{number}/device/id"
  FileUtils.mkdir_p(id)
  File.write("#{id}/vendor", "057e\n")
  File.write("#{id}/product", "#{product}\n")
  path = "#{root}/dev/input/event#{number}"
  File.write(path, "#{mac} #{side} +0 +0 1 0\n")
end

def brick(socket)
  commands = []
  while (length = socket.read(2))
    packet = socket.read(length.unpack1('v'))
    counter, command = packet.unpack('va*')
    bytes = command.bytes
    commands << bytes unless commands.last == bytes # ignore identical renewals
    socket.write([3, counter, 2].pack('vvC')) # EV3 direct reply
  end
  commands
end

def session(root, side, options, steps)
  mac, tag, event = side == 'left' ? [LEFT, 'L', 0] : [RIGHT, 'R', 1]
  input = File.open("#{root}/dev/input/event#{event}", 'r+')
  output, stdout = IO.pipe
  status, info = IO.pipe
  server, client = UNIXSocket.pair
  client.nonblock = false # The CLI expects a blocking RFCOMM stream.
  pid = spawn('bwrap', '--unshare-all', '--as-pid-1', '--die-with-parent', '--clearenv',
              '--ro-bind', '/usr', '/usr', '--ro-bind', '/lib', '/lib',
              '--ro-bind-try', '/lib64', '/lib64', '--ro-bind', "#{root}/devices.so", '/devices.so',
              '--ro-bind', "#{root}/sys", '/sys', '--ro-bind', "#{root}/dev", '/dev',
              '--ro-bind', CLI, '/joyev3', '--setenv', 'LD_PRELOAD', '/devices.so',
              '--json-status-fd', '4', '/joyev3', '--session', '--device', mac,
              '--speed', '42', *options, out: stdout, 3 => client, 4 => info)
  [stdout, info, client].each(&:close)
  peer = Thread.new { brick(server) }
  Timeout.timeout(5) do
    child = JSON.parse(status.readline).fetch('child-pid')
    previous = nil
    steps.each do |x, y, held, button, state, motors|
      input.pwrite(format("%s %s %+d %+d %d %d\n", mac, tag, x, y, held, button), 0)
      loop do
        line = output.gets or raise "#{side} session exited before reporting #{state}"
        row = JSON.parse(line)
        sample = row.fetch_values('side', 'x', 'y', 'held', 'button', 'a', 'b', 'state', 'motors')
        next if sample == previous # periodic refresh of the preceding state
        check([side, x, y, held == 1, button.anybits?(1), button.anybits?(2), button.anybits?(4), state, motors], sample)
        previous = sample
        break
      end
    end
    Process.kill('INT', child)
    output.each_line { |line| JSON.parse(line) }
    _, result = Process.wait2(pid)
    pid = nil
    check(0, result.exitstatus)
    peer.value
  end
ensure
  peer&.kill
  if pid
    Process.kill('KILL', pid)
    Process.wait(pid)
  end
  [input, output, stdout, status, info, server, client].compact.each(&:close)
end

Dir.mktmpdir('joyev3-') do |root|
  system('cc', '-Wall', '-Wextra', '-shared', '-fPIC', File.join(__dir__, 'devices.c'),
         '-o', "#{root}/devices.so", exception: true)
  FileUtils.mkdir_p("#{root}/dev/input")
  device(root, 0, '2006', LEFT, 'L')
  device(root, 1, '2007', RIGHT, 'R')

  # X, Y (evdev and JSON: up is -1), trigger, buttons (shoulder=1, A=2, B=4), state, motors A-D.
  # Change only one axis or the key bitmap at a time, as they're polled separately.
  dry = session(root, 'right', %w[--dry-run --x-port D --y-port A --button-port C], [
    [0, 0, 1, 0, 'locked', STOP],
    [1, 0, 1, 0, 'locked', STOP],
    [1, 0, 0, 0, 'locked', STOP],
    [1, 0, 0, 1, 'locked', STOP],
    [0, 0, 0, 1, 'locked', STOP],
    [0, 0, 0, 0, 'ready', STOP],
    [1, 0, 0, 0, 'ready', STOP],
    [1, 0, 1, 0, 'active', [0, 0, 0, 42]],
    [1, -1, 1, 0, 'active', [42, 0, 0, 42]],
    [1, -1, 1, 1, 'active', [42, 0, 42, 42]],
    [1, -1, 0, 1, 'ready', STOP]
  ])
  check([], dry)

  live = session(root, 'left', %w[--bluetooth 00:16:53:01:02:03 --ports BC], [
    [0, 0, 1, 0, 'locked', STOP],
    [0, 0, 0, 0, 'ready', STOP],
    [0, -1, 0, 0, 'ready', STOP],
    [0, -1, 1, 0, 'active', [0, 42, 42, 0]],
    [0, -1, 0, 0, 'ready', STOP],
    [0, 0, 0, 0, 'ready', STOP],
    [1, 0, 0, 0, 'ready', STOP],
    [1, 0, 1, 0, 'active', [0, 42, -42, 0]]
  ])
  # Wire-level brakes on connection, trigger release and SIGINT during motion.
  brake = [0, 0, 0, 0xa3, 0, 2, 1, 0xa3, 0, 4, 1]
  timed = ->(mask, speed) { [0xaf, 0, mask, 0x81, speed & 255, 0, 0x82, 250, 0, 0, 1] }
  forward = [0, 0, 0] + timed.call(2, 42) + timed.call(4, 42)
  pivot = [0, 0, 0] + timed.call(2, 42) + timed.call(4, -42)
  check([brake, forward, brake, pivot, brake], live)
  clamp = session(root, 'right', %w[--bluetooth 00:16:53:01:02:03 --ports BC --button-port A], [
    [0, 0, 1, 0, 'locked', STOP],
    [0, 0, 0, 2, 'locked', STOP],
    [0, 0, 0, 0, 'ready', STOP],
    [0, 0, 0, 4, 'ready', STOP],
    [0, 0, 1, 2, 'active', [42, 0, 0, 0]],
    [0, 0, 1, 0, 'active', STOP],
    [0, 0, 1, 4, 'active', [-42, 0, 0, 0]],
    [0, 0, 1, 6, 'active', STOP],
    [0, -1, 1, 6, 'active', [0, 42, 42, 0]],
    [0, -1, 1, 4, 'active', [-42, 42, 42, 0]],
    [0, -1, 0, 4, 'ready', STOP]
  ])
  stopped = [0xa3, 0, 1, 1]
  check([brake + stopped, brake + timed.call(1, 42), brake + stopped, brake + timed.call(1, -42),
         brake + stopped, forward + stopped, forward + timed.call(1, -42), brake + stopped], clamp)
  puts 'Session JSON, Joy-Con controls and Bluetooth motion/brakes passed.'
end
