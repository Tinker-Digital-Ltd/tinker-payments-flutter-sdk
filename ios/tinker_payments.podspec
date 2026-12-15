Pod::Spec.new do |s|
  s.name             = 'tinker_payments'
  s.version          = '0.3.0'
  s.summary          = 'Tinker Payments for Flutter.'
  s.description      = 'Bridges the Tinker Payments iOS SDK (StoreKit 2 and Tinker Pay) to Flutter.'
  s.homepage         = 'https://github.com/Tinker-Digital-Ltd/tinker-payments-flutter-sdk'
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = 'Tinker'
  s.source           = { :path => '.' }
  s.source_files     = 'tinker_payments/Sources/tinker_payments/**/*.swift'
  s.dependency 'Flutter'
  s.dependency 'TinkerPayments', '~> 0.2'
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.9'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
end
