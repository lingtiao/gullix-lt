#!/usr/bin/env ruby
# Adds the GullixTunnel Packet Tunnel app-extension target to Runner.xcodeproj.
# Requires the xcodeproj gem (installed in the iOS PoC GitHub Actions workflow).
require 'xcodeproj'

ROOT = File.expand_path('..', __dir__)
PROJECT_PATH = File.join(ROOT, 'Runner.xcodeproj')
TUNNEL_DIR = File.join(ROOT, 'GullixTunnel')
RUNNER_DIR = File.join(ROOT, 'Runner')
BUNDLE_ID = 'top.t2t.gullix.gullixDesktop'
TUNNEL_BUNDLE_ID = "#{BUNDLE_ID}.tunnel"

def abort_with(message)
  warn "add_tunnel_target: #{message}"
  exit 1
end

%w[TunnelProvider.swift GullixCore.swift GullixPacketBridge.swift GullixStorage.swift Info.plist GullixTunnel.entitlements GullixTunnel-Bridging-Header.h libGullixCore.a libGullixCore.h].each do |name|
  abort_with("missing #{File.join(TUNNEL_DIR, name)}") unless File.file?(File.join(TUNNEL_DIR, name))
end
abort_with("missing #{File.join(RUNNER_DIR, 'Runner.entitlements')}") unless File.file?(File.join(RUNNER_DIR, 'Runner.entitlements'))
abort_with("missing #{PROJECT_PATH}") unless File.directory?(PROJECT_PATH)

project = Xcodeproj::Project.open(PROJECT_PATH)
if project.targets.any? { |target| target.name == 'GullixTunnel' }
  puts 'GullixTunnel target already exists; nothing to do'
  exit 0
end

runner = project.targets.find { |target| target.name == 'Runner' }
abort_with('Runner target not found') unless runner

# Add the extension target. Flutter's generated Runner project uses the
# iOS 15.0 deployment target; keep the extension aligned.
target = project.new_target(:app_extension, 'GullixTunnel', :ios, '15.0')

# Source group/file references (path relative to ios/).
group = project.main_group.find_subpath('GullixTunnel', true)
group.name = 'GullixTunnel'
group.path = 'GullixTunnel'
group.source_tree = '<group>'
source_refs = %w[TunnelProvider.swift GullixCore.swift GullixPacketBridge.swift].map do |name|
  group.new_file(name)
end
# The same storage helper is compiled into Runner and GullixTunnel so both
# processes resolve the App Group container identically.
storage_ref = group.new_file('GullixStorage.swift')
source_refs << storage_ref
target.add_file_references(source_refs)
runner.add_file_references([storage_ref])
# Show Info.plist, entitlements, bridging header and generated Go files in Xcode
# without adding them to Sources. The Go archive is linked through OTHER_LDFLAGS.
group.new_file('Info.plist')
group.new_file('GullixTunnel.entitlements')
group.new_file('GullixTunnel-Bridging-Header.h')
group.new_file('libGullixCore.h')
group.new_file('libGullixCore.a')

# Runner entitlements file reference.
runner_group = project.main_group.find_subpath('Runner', false)
if runner_group
  unless runner_group.children.any? { |child| child.respond_to?(:path) && child.path == 'Runner.entitlements' }
    runner_group.new_file('Runner.entitlements')
  end
end

def ensure_system_framework(project, target, framework_name)
  existing = target.frameworks_build_phase.files.any? do |build_file|
    ref = build_file.file_ref
    ref && ref.path && ref.path.end_with?("#{framework_name}.framework")
  end
  return if existing

  frameworks_group = project.frameworks_group
  ref = frameworks_group.children.find do |child|
    child.respond_to?(:path) && child.path && child.path.end_with?("#{framework_name}.framework")
  end
  unless ref
    # Do not let xcodeproj's add_system_framework embed a version-specific
    # DEVELOPER_DIR path (for example iPhoneOS26.0.sdk). Use SDKROOT so the
    # project builds with whichever iOS SDK the runner's Xcode provides.
    ref = frameworks_group.new_file("#{framework_name}.framework")
    ref.name = "#{framework_name}.framework"
    ref.path = "System/Library/Frameworks/#{framework_name}.framework"
    ref.source_tree = 'SDKROOT'
    ref.last_known_file_type = 'wrapper.framework' if ref.respond_to?(:last_known_file_type=)
  end
  target.frameworks_build_phase.add_file_reference(ref, true)
end

ensure_system_framework(project, target, 'NetworkExtension')
ensure_system_framework(project, runner, 'NetworkExtension')

target.build_configurations.each do |config|
  settings = config.build_settings
  settings['PRODUCT_BUNDLE_IDENTIFIER'] = TUNNEL_BUNDLE_ID
  settings['INFOPLIST_FILE'] = 'GullixTunnel/Info.plist'
  settings['SWIFT_VERSION'] = '5.0'
  settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
  settings['TARGETED_DEVICE_FAMILY'] = '1,2'
  settings['GENERATE_INFOPLIST_FILE'] = 'NO'
  settings['MARKETING_VERSION'] = '26.3.0'
  settings['CURRENT_PROJECT_VERSION'] = '20'
  settings['SKIP_INSTALL'] = 'YES'
  settings['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  settings['CODE_SIGN_ENTITLEMENTS'] = 'GullixTunnel/GullixTunnel.entitlements'
  settings['SWIFT_OBJC_BRIDGING_HEADER'] = 'GullixTunnel/GullixTunnel-Bridging-Header.h'
  settings['HEADER_SEARCH_PATHS'] = [
    '$(inherited)',
    '$(SRCROOT)/GullixTunnel',
  ]
  settings['OTHER_LDFLAGS'] = [
    '$(inherited)',
    '$(SRCROOT)/GullixTunnel/libGullixCore.a',
    '-lresolv',
  ]
  settings['PRODUCT_NAME'] = '$(TARGET_NAME)'
  settings['DEFINES_MODULE'] = 'YES'
  settings['LD_RUNPATH_SEARCH_PATHS'] = [
    '$(inherited)',
    '@executable_path/Frameworks',
    '@executable_path/../../Frameworks',
  ]
end

runner.build_configurations.each do |config|
  config.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
end

runner.add_dependency(target)

embed_phase = runner.copy_files_build_phases.find { |phase| phase.name == 'Embed App Extensions' }
unless embed_phase
  embed_phase = runner.new_copy_files_build_phase('Embed App Extensions')
end
embed_phase.dst_subfolder_spec = '13' # PlugIns
unless embed_phase.files.any? { |build_file| build_file.file_ref == target.product_reference }
  build_file = embed_phase.add_file_reference(target.product_reference, true)
  build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] } if build_file.respond_to?(:settings=)
end

# Flutter's "Thin Binary" script phase must run after the extension has been
# embedded; otherwise Xcode reports a cycle inside Runner.
thin_index = runner.build_phases.index { |phase| phase.respond_to?(:name) && phase.name == 'Thin Binary' }
if thin_index
  embed_index = runner.build_phases.index(embed_phase)
  if embed_index && embed_index > thin_index
    runner.build_phases.delete(embed_phase)
    runner.build_phases.insert(thin_index, embed_phase)
  end
end

project.save
puts "Added GullixTunnel target (#{TUNNEL_BUNDLE_ID}) and embedded it in Runner"
