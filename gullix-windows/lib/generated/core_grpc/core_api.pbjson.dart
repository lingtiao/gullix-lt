// This is a generated file - do not edit.
//
// Generated from core_grpc/core_api.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use infoDTODescriptor instead')
const InfoDTO$json = {
  '1': 'InfoDTO',
  '2': [
    {'1': 'Name', '3': 1, '4': 1, '5': 9, '10': 'Name'},
    {'1': 'Status', '3': 2, '4': 1, '5': 9, '10': 'Status'},
    {'1': 'MasterName', '3': 3, '4': 1, '5': 9, '10': 'MasterName'},
    {'1': 'Addr', '3': 4, '4': 1, '5': 9, '10': 'Addr'},
    {'1': 'TunAddr', '3': 5, '4': 1, '5': 9, '10': 'TunAddr'},
    {'1': 'ConnectTime', '3': 6, '4': 1, '5': 9, '10': 'ConnectTime'},
    {'1': 'ActiveTime', '3': 7, '4': 1, '5': 9, '10': 'ActiveTime'},
    {'1': 'ForwardNum', '3': 8, '4': 1, '5': 5, '10': 'ForwardNum'},
    {'1': 'PublicKey', '3': 9, '4': 1, '5': 9, '10': 'PublicKey'},
    {'1': 'Delay', '3': 10, '4': 1, '5': 9, '10': 'Delay'},
    {'1': 'RelayPublicKey', '3': 11, '4': 1, '5': 9, '10': 'RelayPublicKey'},
  ],
};

/// Descriptor for `InfoDTO`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List infoDTODescriptor = $convert.base64Decode(
    'CgdJbmZvRFRPEhIKBE5hbWUYASABKAlSBE5hbWUSFgoGU3RhdHVzGAIgASgJUgZTdGF0dXMSHg'
    'oKTWFzdGVyTmFtZRgDIAEoCVIKTWFzdGVyTmFtZRISCgRBZGRyGAQgASgJUgRBZGRyEhgKB1R1'
    'bkFkZHIYBSABKAlSB1R1bkFkZHISIAoLQ29ubmVjdFRpbWUYBiABKAlSC0Nvbm5lY3RUaW1lEh'
    '4KCkFjdGl2ZVRpbWUYByABKAlSCkFjdGl2ZVRpbWUSHgoKRm9yd2FyZE51bRgIIAEoBVIKRm9y'
    'd2FyZE51bRIcCglQdWJsaWNLZXkYCSABKAlSCVB1YmxpY0tleRIUCgVEZWxheRgKIAEoCVIFRG'
    'VsYXkSJgoOUmVsYXlQdWJsaWNLZXkYCyABKAlSDlJlbGF5UHVibGljS2V5');

@$core.Deprecated('Use forwardDTODescriptor instead')
const ForwardDTO$json = {
  '1': 'ForwardDTO',
  '2': [
    {'1': 'Name', '3': 1, '4': 1, '5': 9, '10': 'Name'},
    {'1': 'Notice', '3': 2, '4': 1, '5': 9, '10': 'Notice'},
    {'1': 'Master', '3': 3, '4': 1, '5': 8, '10': 'Master'},
    {'1': 'TargetName', '3': 4, '4': 1, '5': 9, '10': 'TargetName'},
    {'1': 'LAddr', '3': 5, '4': 1, '5': 9, '10': 'LAddr'},
    {'1': 'RAddr', '3': 6, '4': 1, '5': 9, '10': 'RAddr'},
    {'1': 'Proto', '3': 7, '4': 1, '5': 9, '10': 'Proto'},
    {'1': 'TargetPublicKey', '3': 8, '4': 1, '5': 9, '10': 'TargetPublicKey'},
  ],
};

/// Descriptor for `ForwardDTO`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List forwardDTODescriptor = $convert.base64Decode(
    'CgpGb3J3YXJkRFRPEhIKBE5hbWUYASABKAlSBE5hbWUSFgoGTm90aWNlGAIgASgJUgZOb3RpY2'
    'USFgoGTWFzdGVyGAMgASgIUgZNYXN0ZXISHgoKVGFyZ2V0TmFtZRgEIAEoCVIKVGFyZ2V0TmFt'
    'ZRIUCgVMQWRkchgFIAEoCVIFTEFkZHISFAoFUkFkZHIYBiABKAlSBVJBZGRyEhQKBVByb3RvGA'
    'cgASgJUgVQcm90bxIoCg9UYXJnZXRQdWJsaWNLZXkYCCABKAlSD1RhcmdldFB1YmxpY0tleQ==');

@$core.Deprecated('Use appConfigDTODescriptor instead')
const AppConfigDTO$json = {
  '1': 'AppConfigDTO',
  '2': [
    {'1': 'PublicKey', '3': 1, '4': 1, '5': 9, '10': 'PublicKey'},
    {'1': 'PassKey', '3': 2, '4': 1, '5': 9, '10': 'PassKey'},
    {'1': 'DaemonAddr', '3': 3, '4': 1, '5': 9, '10': 'DaemonAddr'},
    {'1': 'ListenPort', '3': 4, '4': 1, '5': 9, '10': 'ListenPort'},
    {'1': 'Name', '3': 5, '4': 1, '5': 9, '10': 'Name'},
    {'1': 'ForwardOn', '3': 6, '4': 1, '5': 8, '10': 'ForwardOn'},
    {'1': 'ForwardPath', '3': 7, '4': 1, '5': 9, '10': 'ForwardPath'},
    {'1': 'TunOn', '3': 8, '4': 1, '5': 8, '10': 'TunOn'},
    {'1': 'AutoForward', '3': 9, '4': 1, '5': 8, '10': 'AutoForward'},
    {'1': 'IPPool', '3': 10, '4': 1, '5': 9, '10': 'IPPool'},
    {'1': 'Gateway', '3': 11, '4': 1, '5': 9, '10': 'Gateway'},
    {'1': 'CopyNetWork', '3': 12, '4': 1, '5': 8, '10': 'CopyNetWork'},
    {'1': 'FirstTime', '3': 13, '4': 1, '5': 8, '10': 'FirstTime'},
    {'1': 'WhiteListMode', '3': 14, '4': 1, '5': 8, '10': 'WhiteListMode'},
    {
      '1': 'Whitelist',
      '3': 15,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.AppConfigDTO.WhitelistEntry',
      '10': 'Whitelist'
    },
  ],
  '3': [AppConfigDTO_WhitelistEntry$json],
};

@$core.Deprecated('Use appConfigDTODescriptor instead')
const AppConfigDTO_WhitelistEntry$json = {
  '1': 'WhitelistEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `AppConfigDTO`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List appConfigDTODescriptor = $convert.base64Decode(
    'CgxBcHBDb25maWdEVE8SHAoJUHVibGljS2V5GAEgASgJUglQdWJsaWNLZXkSGAoHUGFzc0tleR'
    'gCIAEoCVIHUGFzc0tleRIeCgpEYWVtb25BZGRyGAMgASgJUgpEYWVtb25BZGRyEh4KCkxpc3Rl'
    'blBvcnQYBCABKAlSCkxpc3RlblBvcnQSEgoETmFtZRgFIAEoCVIETmFtZRIcCglGb3J3YXJkT2'
    '4YBiABKAhSCUZvcndhcmRPbhIgCgtGb3J3YXJkUGF0aBgHIAEoCVILRm9yd2FyZFBhdGgSFAoF'
    'VHVuT24YCCABKAhSBVR1bk9uEiAKC0F1dG9Gb3J3YXJkGAkgASgIUgtBdXRvRm9yd2FyZBIWCg'
    'ZJUFBvb2wYCiABKAlSBklQUG9vbBIYCgdHYXRld2F5GAsgASgJUgdHYXRld2F5EiAKC0NvcHlO'
    'ZXRXb3JrGAwgASgIUgtDb3B5TmV0V29yaxIcCglGaXJzdFRpbWUYDSABKAhSCUZpcnN0VGltZR'
    'IkCg1XaGl0ZUxpc3RNb2RlGA4gASgIUg1XaGl0ZUxpc3RNb2RlEkMKCVdoaXRlbGlzdBgPIAMo'
    'CzIlLkpldHR5TmF0LkFwcENvbmZpZ0RUTy5XaGl0ZWxpc3RFbnRyeVIJV2hpdGVsaXN0GjwKDl'
    'doaXRlbGlzdEVudHJ5EhAKA2tleRgBIAEoCVIDa2V5EhQKBXZhbHVlGAIgASgJUgV2YWx1ZToC'
    'OAE=');

@$core.Deprecated('Use forwardServerDTODescriptor instead')
const ForwardServerDTO$json = {
  '1': 'ForwardServerDTO',
  '2': [
    {'1': 'Name', '3': 1, '4': 1, '5': 9, '10': 'Name'},
    {'1': 'LAddr', '3': 2, '4': 1, '5': 9, '10': 'LAddr'},
    {'1': 'Proto', '3': 3, '4': 1, '5': 9, '10': 'Proto'},
    {'1': 'Notice', '3': 4, '4': 1, '5': 9, '10': 'Notice'},
  ],
};

/// Descriptor for `ForwardServerDTO`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List forwardServerDTODescriptor = $convert.base64Decode(
    'ChBGb3J3YXJkU2VydmVyRFRPEhIKBE5hbWUYASABKAlSBE5hbWUSFAoFTEFkZHIYAiABKAlSBU'
    'xBZGRyEhQKBVByb3RvGAMgASgJUgVQcm90bxIWCgZOb3RpY2UYBCABKAlSBk5vdGljZQ==');

@$core.Deprecated('Use baseResponseDescriptor instead')
const BaseResponse$json = {
  '1': 'BaseResponse',
  '2': [
    {'1': 'Success', '3': 1, '4': 1, '5': 8, '10': 'Success'},
    {'1': 'Message', '3': 2, '4': 1, '5': 9, '10': 'Message'},
  ],
};

/// Descriptor for `BaseResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List baseResponseDescriptor = $convert.base64Decode(
    'CgxCYXNlUmVzcG9uc2USGAoHU3VjY2VzcxgBIAEoCFIHU3VjY2VzcxIYCgdNZXNzYWdlGAIgAS'
    'gJUgdNZXNzYWdl');

@$core.Deprecated('Use coreMsgDescriptor instead')
const CoreMsg$json = {
  '1': 'CoreMsg',
  '2': [
    {'1': 'Level', '3': 1, '4': 1, '5': 5, '10': 'Level'},
    {'1': 'Message', '3': 2, '4': 1, '5': 9, '10': 'Message'},
  ],
};

/// Descriptor for `CoreMsg`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List coreMsgDescriptor = $convert.base64Decode(
    'CgdDb3JlTXNnEhQKBUxldmVsGAEgASgFUgVMZXZlbBIYCgdNZXNzYWdlGAIgASgJUgdNZXNzYW'
    'dl');

@$core.Deprecated('Use nullRequestDescriptor instead')
const NullRequest$json = {
  '1': 'NullRequest',
};

/// Descriptor for `NullRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List nullRequestDescriptor =
    $convert.base64Decode('CgtOdWxsUmVxdWVzdA==');

@$core.Deprecated('Use getAllConnectionsRequestDescriptor instead')
const GetAllConnectionsRequest$json = {
  '1': 'GetAllConnectionsRequest',
  '2': [
    {
      '1': 'include_discovery_presence',
      '3': 1,
      '4': 1,
      '5': 8,
      '10': 'includeDiscoveryPresence'
    },
  ],
};

/// Descriptor for `GetAllConnectionsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getAllConnectionsRequestDescriptor =
    $convert.base64Decode(
        'ChhHZXRBbGxDb25uZWN0aW9uc1JlcXVlc3QSPAoaaW5jbHVkZV9kaXNjb3ZlcnlfcHJlc2VuY2'
        'UYASABKAhSGGluY2x1ZGVEaXNjb3ZlcnlQcmVzZW5jZQ==');

@$core.Deprecated('Use discoveryRegistrationDescriptor instead')
const DiscoveryRegistration$json = {
  '1': 'DiscoveryRegistration',
  '2': [
    {'1': 'public_key', '3': 1, '4': 1, '5': 9, '10': 'publicKey'},
    {'1': 'endpoints', '3': 2, '4': 3, '5': 9, '10': 'endpoints'},
  ],
};

/// Descriptor for `DiscoveryRegistration`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List discoveryRegistrationDescriptor = $convert.base64Decode(
    'ChVEaXNjb3ZlcnlSZWdpc3RyYXRpb24SHQoKcHVibGljX2tleRgBIAEoCVIJcHVibGljS2V5Eh'
    'wKCWVuZHBvaW50cxgCIAMoCVIJZW5kcG9pbnRz');

@$core.Deprecated('Use discoverySiteDescriptor instead')
const DiscoverySite$json = {
  '1': 'DiscoverySite',
  '2': [
    {'1': 'public_key', '3': 1, '4': 1, '5': 9, '10': 'publicKey'},
    {'1': 'healthy', '3': 2, '4': 1, '5': 8, '10': 'healthy'},
    {
      '1': 'registrations',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.DiscoveryRegistration',
      '10': 'registrations'
    },
    {'1': 'truncated', '3': 4, '4': 1, '5': 8, '10': 'truncated'},
  ],
};

/// Descriptor for `DiscoverySite`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List discoverySiteDescriptor = $convert.base64Decode(
    'Cg1EaXNjb3ZlcnlTaXRlEh0KCnB1YmxpY19rZXkYASABKAlSCXB1YmxpY0tleRIYCgdoZWFsdG'
    'h5GAIgASgIUgdoZWFsdGh5EkUKDXJlZ2lzdHJhdGlvbnMYAyADKAsyHy5KZXR0eU5hdC5EaXNj'
    'b3ZlcnlSZWdpc3RyYXRpb25SDXJlZ2lzdHJhdGlvbnMSHAoJdHJ1bmNhdGVkGAQgASgIUgl0cn'
    'VuY2F0ZWQ=');

@$core.Deprecated('Use getAllConnectionsResponseDescriptor instead')
const GetAllConnectionsResponse$json = {
  '1': 'GetAllConnectionsResponse',
  '2': [
    {
      '1': 'list',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.InfoDTO',
      '10': 'list'
    },
    {'1': 'total', '3': 2, '4': 1, '5': 5, '10': 'total'},
    {
      '1': 'discovery_sites',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.DiscoverySite',
      '10': 'discoverySites'
    },
  ],
};

/// Descriptor for `GetAllConnectionsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getAllConnectionsResponseDescriptor = $convert.base64Decode(
    'ChlHZXRBbGxDb25uZWN0aW9uc1Jlc3BvbnNlEiUKBGxpc3QYASADKAsyES5KZXR0eU5hdC5Jbm'
    'ZvRFRPUgRsaXN0EhQKBXRvdGFsGAIgASgFUgV0b3RhbBJACg9kaXNjb3Zlcnlfc2l0ZXMYAyAD'
    'KAsyFy5KZXR0eU5hdC5EaXNjb3ZlcnlTaXRlUg5kaXNjb3ZlcnlTaXRlcw==');

@$core.Deprecated('Use getOnForwardServersRequestDescriptor instead')
const GetOnForwardServersRequest$json = {
  '1': 'GetOnForwardServersRequest',
};

/// Descriptor for `GetOnForwardServersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getOnForwardServersRequestDescriptor =
    $convert.base64Decode('ChpHZXRPbkZvcndhcmRTZXJ2ZXJzUmVxdWVzdA==');

@$core.Deprecated('Use getOnForwardServersResponseDescriptor instead')
const GetOnForwardServersResponse$json = {
  '1': 'GetOnForwardServersResponse',
  '2': [
    {
      '1': 'list',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.ForwardDTO',
      '10': 'list'
    },
    {'1': 'total', '3': 2, '4': 1, '5': 5, '10': 'total'},
  ],
};

/// Descriptor for `GetOnForwardServersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getOnForwardServersResponseDescriptor =
    $convert.base64Decode(
        'ChtHZXRPbkZvcndhcmRTZXJ2ZXJzUmVzcG9uc2USKAoEbGlzdBgBIAMoCzIULkpldHR5TmF0Lk'
        'ZvcndhcmREVE9SBGxpc3QSFAoFdG90YWwYAiABKAVSBXRvdGFs');

@$core.Deprecated('Use getCoreConfigRequestDescriptor instead')
const GetCoreConfigRequest$json = {
  '1': 'GetCoreConfigRequest',
};

/// Descriptor for `GetCoreConfigRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCoreConfigRequestDescriptor =
    $convert.base64Decode('ChRHZXRDb3JlQ29uZmlnUmVxdWVzdA==');

@$core.Deprecated('Use getCoreConfigResponseDescriptor instead')
const GetCoreConfigResponse$json = {
  '1': 'GetCoreConfigResponse',
  '2': [
    {'1': 'Success', '3': 1, '4': 1, '5': 8, '10': 'Success'},
    {
      '1': 'data',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.AppConfigDTO',
      '10': 'data'
    },
  ],
};

/// Descriptor for `GetCoreConfigResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCoreConfigResponseDescriptor = $convert.base64Decode(
    'ChVHZXRDb3JlQ29uZmlnUmVzcG9uc2USGAoHU3VjY2VzcxgBIAEoCFIHU3VjY2VzcxIqCgRkYX'
    'RhGAIgASgLMhYuSmV0dHlOYXQuQXBwQ29uZmlnRFRPUgRkYXRh');

@$core.Deprecated('Use updateConfigRequestDescriptor instead')
const UpdateConfigRequest$json = {
  '1': 'UpdateConfigRequest',
  '2': [
    {
      '1': 'data',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.AppConfigDTO',
      '10': 'data'
    },
  ],
};

/// Descriptor for `UpdateConfigRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateConfigRequestDescriptor = $convert.base64Decode(
    'ChNVcGRhdGVDb25maWdSZXF1ZXN0EioKBGRhdGEYASABKAsyFi5KZXR0eU5hdC5BcHBDb25maW'
    'dEVE9SBGRhdGE=');

@$core.Deprecated('Use getInfoByNameRequestDescriptor instead')
const GetInfoByNameRequest$json = {
  '1': 'GetInfoByNameRequest',
  '2': [
    {'1': 'Name', '3': 1, '4': 1, '5': 9, '10': 'Name'},
  ],
};

/// Descriptor for `GetInfoByNameRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getInfoByNameRequestDescriptor = $convert
    .base64Decode('ChRHZXRJbmZvQnlOYW1lUmVxdWVzdBISCgROYW1lGAEgASgJUgROYW1l');

@$core.Deprecated('Use getInfoByNameResponseDescriptor instead')
const GetInfoByNameResponse$json = {
  '1': 'GetInfoByNameResponse',
  '2': [
    {'1': 'Success', '3': 1, '4': 1, '5': 8, '10': 'Success'},
    {
      '1': 'data',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.InfoDTO',
      '10': 'data'
    },
  ],
};

/// Descriptor for `GetInfoByNameResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getInfoByNameResponseDescriptor = $convert.base64Decode(
    'ChVHZXRJbmZvQnlOYW1lUmVzcG9uc2USGAoHU3VjY2VzcxgBIAEoCFIHU3VjY2VzcxIlCgRkYX'
    'RhGAIgASgLMhEuSmV0dHlOYXQuSW5mb0RUT1IEZGF0YQ==');

@$core.Deprecated('Use getInfoConnectionsResponseDescriptor instead')
const GetInfoConnectionsResponse$json = {
  '1': 'GetInfoConnectionsResponse',
  '2': [
    {'1': 'Success', '3': 1, '4': 1, '5': 8, '10': 'Success'},
    {'1': 'list', '3': 2, '4': 3, '5': 9, '10': 'list'},
  ],
};

/// Descriptor for `GetInfoConnectionsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getInfoConnectionsResponseDescriptor =
    $convert.base64Decode(
        'ChpHZXRJbmZvQ29ubmVjdGlvbnNSZXNwb25zZRIYCgdTdWNjZXNzGAEgASgIUgdTdWNjZXNzEh'
        'IKBGxpc3QYAiADKAlSBGxpc3Q=');

@$core.Deprecated('Use getInfoForwardsResponseDescriptor instead')
const GetInfoForwardsResponse$json = {
  '1': 'GetInfoForwardsResponse',
  '2': [
    {'1': 'Success', '3': 1, '4': 1, '5': 8, '10': 'Success'},
    {
      '1': 'list',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.ForwardServerDTO',
      '10': 'list'
    },
  ],
};

/// Descriptor for `GetInfoForwardsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getInfoForwardsResponseDescriptor =
    $convert.base64Decode(
        'ChdHZXRJbmZvRm9yd2FyZHNSZXNwb25zZRIYCgdTdWNjZXNzGAEgASgIUgdTdWNjZXNzEi4KBG'
        'xpc3QYAiADKAsyGi5KZXR0eU5hdC5Gb3J3YXJkU2VydmVyRFRPUgRsaXN0');

@$core.Deprecated('Use getInfoOnForwardsResponseDescriptor instead')
const GetInfoOnForwardsResponse$json = {
  '1': 'GetInfoOnForwardsResponse',
  '2': [
    {'1': 'Success', '3': 1, '4': 1, '5': 8, '10': 'Success'},
    {
      '1': 'list',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.ForwardDTO',
      '10': 'list'
    },
  ],
};

/// Descriptor for `GetInfoOnForwardsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getInfoOnForwardsResponseDescriptor =
    $convert.base64Decode(
        'ChlHZXRJbmZvT25Gb3J3YXJkc1Jlc3BvbnNlEhgKB1N1Y2Nlc3MYASABKAhSB1N1Y2Nlc3MSKA'
        'oEbGlzdBgCIAMoCzIULkpldHR5TmF0LkZvcndhcmREVE9SBGxpc3Q=');

@$core.Deprecated('Use setNewForwardRequestDescriptor instead')
const SetNewForwardRequest$json = {
  '1': 'SetNewForwardRequest',
  '2': [
    {'1': 'IP', '3': 1, '4': 1, '5': 9, '10': 'IP'},
    {'1': 'Proto', '3': 2, '4': 1, '5': 9, '10': 'Proto'},
    {'1': 'Ports', '3': 3, '4': 3, '5': 9, '10': 'Ports'},
    {'1': 'Notice', '3': 4, '4': 1, '5': 9, '10': 'Notice'},
  ],
};

/// Descriptor for `SetNewForwardRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setNewForwardRequestDescriptor = $convert.base64Decode(
    'ChRTZXROZXdGb3J3YXJkUmVxdWVzdBIOCgJJUBgBIAEoCVICSVASFAoFUHJvdG8YAiABKAlSBV'
    'Byb3RvEhQKBVBvcnRzGAMgAygJUgVQb3J0cxIWCgZOb3RpY2UYBCABKAlSBk5vdGljZQ==');

@$core.Deprecated('Use stopOnForwardServerRequestDescriptor instead')
const StopOnForwardServerRequest$json = {
  '1': 'StopOnForwardServerRequest',
  '2': [
    {'1': 'InfoName', '3': 1, '4': 1, '5': 9, '10': 'InfoName'},
    {'1': 'ForwardName', '3': 2, '4': 1, '5': 9, '10': 'ForwardName'},
  ],
};

/// Descriptor for `StopOnForwardServerRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stopOnForwardServerRequestDescriptor =
    $convert.base64Decode(
        'ChpTdG9wT25Gb3J3YXJkU2VydmVyUmVxdWVzdBIaCghJbmZvTmFtZRgBIAEoCVIISW5mb05hbW'
        'USIAoLRm9yd2FyZE5hbWUYAiABKAlSC0ZvcndhcmROYW1l');

@$core.Deprecated('Use deleteForwardServerRequestDescriptor instead')
const DeleteForwardServerRequest$json = {
  '1': 'DeleteForwardServerRequest',
  '2': [
    {'1': 'ForwardName', '3': 1, '4': 3, '5': 9, '10': 'ForwardName'},
  ],
};

/// Descriptor for `DeleteForwardServerRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteForwardServerRequestDescriptor =
    $convert.base64Decode(
        'ChpEZWxldGVGb3J3YXJkU2VydmVyUmVxdWVzdBIgCgtGb3J3YXJkTmFtZRgBIAMoCVILRm9yd2'
        'FyZE5hbWU=');

@$core.Deprecated('Use directConnectRequestDescriptor instead')
const DirectConnectRequest$json = {
  '1': 'DirectConnectRequest',
  '2': [
    {'1': 'Addr', '3': 1, '4': 1, '5': 9, '10': 'Addr'},
  ],
};

/// Descriptor for `DirectConnectRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List directConnectRequestDescriptor = $convert
    .base64Decode('ChREaXJlY3RDb25uZWN0UmVxdWVzdBISCgRBZGRyGAEgASgJUgRBZGRy');

@$core.Deprecated('Use jettyConnectRequestDescriptor instead')
const JettyConnectRequest$json = {
  '1': 'JettyConnectRequest',
  '2': [
    {'1': 'From', '3': 1, '4': 1, '5': 9, '10': 'From'},
    {'1': 'Target', '3': 2, '4': 1, '5': 9, '10': 'Target'},
  ],
};

/// Descriptor for `JettyConnectRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List jettyConnectRequestDescriptor = $convert.base64Decode(
    'ChNKZXR0eUNvbm5lY3RSZXF1ZXN0EhIKBEZyb20YASABKAlSBEZyb20SFgoGVGFyZ2V0GAIgAS'
    'gJUgZUYXJnZXQ=');

@$core.Deprecated('Use subscribeConnectRequestDescriptor instead')
const SubscribeConnectRequest$json = {
  '1': 'SubscribeConnectRequest',
};

/// Descriptor for `SubscribeConnectRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List subscribeConnectRequestDescriptor =
    $convert.base64Decode('ChdTdWJzY3JpYmVDb25uZWN0UmVxdWVzdA==');

@$core.Deprecated('Use infoConnectedDescriptor instead')
const InfoConnected$json = {
  '1': 'InfoConnected',
  '2': [
    {'1': 'IsConnect', '3': 2, '4': 1, '5': 8, '10': 'IsConnect'},
    {
      '1': 'info',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.InfoDTO',
      '10': 'info'
    },
  ],
};

/// Descriptor for `InfoConnected`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List infoConnectedDescriptor = $convert.base64Decode(
    'Cg1JbmZvQ29ubmVjdGVkEhwKCUlzQ29ubmVjdBgCIAEoCFIJSXNDb25uZWN0EiUKBGluZm8YAS'
    'ABKAsyES5KZXR0eU5hdC5JbmZvRFRPUgRpbmZv');

@$core.Deprecated('Use newForwardMsgDescriptor instead')
const NewForwardMsg$json = {
  '1': 'NewForwardMsg',
  '2': [
    {'1': 'IsStart', '3': 1, '4': 1, '5': 8, '10': 'IsStart'},
    {
      '1': 'forward',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.ForwardDTO',
      '10': 'forward'
    },
  ],
};

/// Descriptor for `NewForwardMsg`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List newForwardMsgDescriptor = $convert.base64Decode(
    'Cg1OZXdGb3J3YXJkTXNnEhgKB0lzU3RhcnQYASABKAhSB0lzU3RhcnQSLgoHZm9yd2FyZBgCIA'
    'EoCzIULkpldHR5TmF0LkZvcndhcmREVE9SB2ZvcndhcmQ=');

@$core.Deprecated('Use currentSpeedMsgDescriptor instead')
const CurrentSpeedMsg$json = {
  '1': 'CurrentSpeedMsg',
  '2': [
    {'1': 'up', '3': 1, '4': 1, '5': 6, '10': 'up'},
    {'1': 'down', '3': 2, '4': 1, '5': 6, '10': 'down'},
  ],
};

/// Descriptor for `CurrentSpeedMsg`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List currentSpeedMsgDescriptor = $convert.base64Decode(
    'Cg9DdXJyZW50U3BlZWRNc2cSDgoCdXAYASABKAZSAnVwEhIKBGRvd24YAiABKAZSBGRvd24=');

@$core.Deprecated('Use getViewInfoResponseDescriptor instead')
const GetViewInfoResponse$json = {
  '1': 'GetViewInfoResponse',
  '2': [
    {'1': 'ConnectionNum', '3': 1, '4': 1, '5': 5, '10': 'ConnectionNum'},
    {'1': 'OnForwardNum', '3': 2, '4': 1, '5': 5, '10': 'OnForwardNum'},
    {'1': 'Network', '3': 3, '4': 1, '5': 9, '10': 'Network'},
    {
      '1': 'NetworkDiagnostic',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.NetworkDiagnosticDTO',
      '10': 'NetworkDiagnostic'
    },
    {
      '1': 'SupportsPinnedAddressFallback',
      '3': 5,
      '4': 1,
      '5': 8,
      '10': 'SupportsPinnedAddressFallback'
    },
  ],
};

/// Descriptor for `GetViewInfoResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getViewInfoResponseDescriptor = $convert.base64Decode(
    'ChNHZXRWaWV3SW5mb1Jlc3BvbnNlEiQKDUNvbm5lY3Rpb25OdW0YASABKAVSDUNvbm5lY3Rpb2'
    '5OdW0SIgoMT25Gb3J3YXJkTnVtGAIgASgFUgxPbkZvcndhcmROdW0SGAoHTmV0d29yaxgDIAEo'
    'CVIHTmV0d29yaxJMChFOZXR3b3JrRGlhZ25vc3RpYxgEIAEoCzIeLkpldHR5TmF0Lk5ldHdvcm'
    'tEaWFnbm9zdGljRFRPUhFOZXR3b3JrRGlhZ25vc3RpYxJECh1TdXBwb3J0c1Bpbm5lZEFkZHJl'
    'c3NGYWxsYmFjaxgFIAEoCFIdU3VwcG9ydHNQaW5uZWRBZGRyZXNzRmFsbGJhY2s=');

@$core.Deprecated('Use getVersionResponseDescriptor instead')
const GetVersionResponse$json = {
  '1': 'GetVersionResponse',
  '2': [
    {'1': 'Version', '3': 1, '4': 1, '5': 9, '10': 'Version'},
    {'1': 'Commit', '3': 2, '4': 1, '5': 9, '10': 'Commit'},
    {'1': 'Date', '3': 3, '4': 1, '5': 9, '10': 'Date'},
    {'1': 'Go', '3': 4, '4': 1, '5': 9, '10': 'Go'},
    {'1': 'Platform', '3': 5, '4': 1, '5': 9, '10': 'Platform'},
    {'1': 'Dirty', '3': 6, '4': 1, '5': 8, '10': 'Dirty'},
  ],
};

/// Descriptor for `GetVersionResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getVersionResponseDescriptor = $convert.base64Decode(
    'ChJHZXRWZXJzaW9uUmVzcG9uc2USGAoHVmVyc2lvbhgBIAEoCVIHVmVyc2lvbhIWCgZDb21taX'
    'QYAiABKAlSBkNvbW1pdBISCgREYXRlGAMgASgJUgREYXRlEg4KAkdvGAQgASgJUgJHbxIaCghQ'
    'bGF0Zm9ybRgFIAEoCVIIUGxhdGZvcm0SFAoFRGlydHkYBiABKAhSBURpcnR5');

@$core.Deprecated('Use toPubKeyConnectRequestDescriptor instead')
const ToPubKeyConnectRequest$json = {
  '1': 'ToPubKeyConnectRequest',
  '2': [
    {'1': 'PubKey', '3': 1, '4': 1, '5': 9, '10': 'PubKey'},
  ],
};

/// Descriptor for `ToPubKeyConnectRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List toPubKeyConnectRequestDescriptor =
    $convert.base64Decode(
        'ChZUb1B1YktleUNvbm5lY3RSZXF1ZXN0EhYKBlB1YktleRgBIAEoCVIGUHViS2V5');

@$core.Deprecated('Use openForwardRequestDescriptor instead')
const OpenForwardRequest$json = {
  '1': 'OpenForwardRequest',
  '2': [
    {'1': 'TargetName', '3': 1, '4': 1, '5': 9, '10': 'TargetName'},
    {'1': 'ForwardName', '3': 2, '4': 1, '5': 9, '10': 'ForwardName'},
    {'1': 'ListenAddr', '3': 3, '4': 1, '5': 9, '10': 'ListenAddr'},
  ],
};

/// Descriptor for `OpenForwardRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List openForwardRequestDescriptor = $convert.base64Decode(
    'ChJPcGVuRm9yd2FyZFJlcXVlc3QSHgoKVGFyZ2V0TmFtZRgBIAEoCVIKVGFyZ2V0TmFtZRIgCg'
    'tGb3J3YXJkTmFtZRgCIAEoCVILRm9yd2FyZE5hbWUSHgoKTGlzdGVuQWRkchgDIAEoCVIKTGlz'
    'dGVuQWRkcg==');

@$core.Deprecated('Use trustPeerRequestDescriptor instead')
const TrustPeerRequest$json = {
  '1': 'TrustPeerRequest',
  '2': [
    {'1': 'PublicKey', '3': 1, '4': 1, '5': 9, '10': 'PublicKey'},
    {'1': 'Label', '3': 2, '4': 1, '5': 9, '10': 'Label'},
    {'1': 'Remove', '3': 3, '4': 1, '5': 8, '10': 'Remove'},
  ],
};

/// Descriptor for `TrustPeerRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List trustPeerRequestDescriptor = $convert.base64Decode(
    'ChBUcnVzdFBlZXJSZXF1ZXN0EhwKCVB1YmxpY0tleRgBIAEoCVIJUHVibGljS2V5EhQKBUxhYm'
    'VsGAIgASgJUgVMYWJlbBIWCgZSZW1vdmUYAyABKAhSBlJlbW92ZQ==');

@$core.Deprecated('Use peerPermissionGrantDescriptor instead')
const PeerPermissionGrant$json = {
  '1': 'PeerPermissionGrant',
  '2': [
    {'1': 'Capability', '3': 1, '4': 1, '5': 9, '10': 'Capability'},
    {'1': 'Network', '3': 2, '4': 1, '5': 9, '10': 'Network'},
    {'1': 'Protocol', '3': 3, '4': 1, '5': 9, '10': 'Protocol'},
    {'1': 'PortStart', '3': 4, '4': 1, '5': 13, '10': 'PortStart'},
    {'1': 'PortEnd', '3': 5, '4': 1, '5': 13, '10': 'PortEnd'},
  ],
};

/// Descriptor for `PeerPermissionGrant`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List peerPermissionGrantDescriptor = $convert.base64Decode(
    'ChNQZWVyUGVybWlzc2lvbkdyYW50Eh4KCkNhcGFiaWxpdHkYASABKAlSCkNhcGFiaWxpdHkSGA'
    'oHTmV0d29yaxgCIAEoCVIHTmV0d29yaxIaCghQcm90b2NvbBgDIAEoCVIIUHJvdG9jb2wSHAoJ'
    'UG9ydFN0YXJ0GAQgASgNUglQb3J0U3RhcnQSGAoHUG9ydEVuZBgFIAEoDVIHUG9ydEVuZA==');

@$core.Deprecated('Use getPeerPermissionsRequestDescriptor instead')
const GetPeerPermissionsRequest$json = {
  '1': 'GetPeerPermissionsRequest',
  '2': [
    {'1': 'PublicKey', '3': 1, '4': 1, '5': 9, '10': 'PublicKey'},
  ],
};

/// Descriptor for `GetPeerPermissionsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getPeerPermissionsRequestDescriptor =
    $convert.base64Decode(
        'ChlHZXRQZWVyUGVybWlzc2lvbnNSZXF1ZXN0EhwKCVB1YmxpY0tleRgBIAEoCVIJUHVibGljS2'
        'V5');

@$core.Deprecated('Use peerAdvertisedRouteDescriptor instead')
const PeerAdvertisedRoute$json = {
  '1': 'PeerAdvertisedRoute',
  '2': [
    {'1': 'Network', '3': 1, '4': 1, '5': 9, '10': 'Network'},
    {'1': 'Authorized', '3': 2, '4': 1, '5': 8, '10': 'Authorized'},
    {'1': 'Installed', '3': 3, '4': 1, '5': 8, '10': 'Installed'},
    {'1': 'State', '3': 4, '4': 1, '5': 9, '10': 'State'},
    {'1': 'Detail', '3': 5, '4': 1, '5': 9, '10': 'Detail'},
  ],
};

/// Descriptor for `PeerAdvertisedRoute`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List peerAdvertisedRouteDescriptor = $convert.base64Decode(
    'ChNQZWVyQWR2ZXJ0aXNlZFJvdXRlEhgKB05ldHdvcmsYASABKAlSB05ldHdvcmsSHgoKQXV0aG'
    '9yaXplZBgCIAEoCFIKQXV0aG9yaXplZBIcCglJbnN0YWxsZWQYAyABKAhSCUluc3RhbGxlZBIU'
    'CgVTdGF0ZRgEIAEoCVIFU3RhdGUSFgoGRGV0YWlsGAUgASgJUgZEZXRhaWw=');

@$core.Deprecated('Use getPeerPermissionsResponseDescriptor instead')
const GetPeerPermissionsResponse$json = {
  '1': 'GetPeerPermissionsResponse',
  '2': [
    {
      '1': 'Grants',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.PeerPermissionGrant',
      '10': 'Grants'
    },
    {
      '1': 'Routes',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.PeerAdvertisedRoute',
      '10': 'Routes'
    },
    {'1': 'AccountPeer', '3': 3, '4': 1, '5': 8, '10': 'AccountPeer'},
  ],
};

/// Descriptor for `GetPeerPermissionsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getPeerPermissionsResponseDescriptor = $convert.base64Decode(
    'ChpHZXRQZWVyUGVybWlzc2lvbnNSZXNwb25zZRI1CgZHcmFudHMYASADKAsyHS5KZXR0eU5hdC'
    '5QZWVyUGVybWlzc2lvbkdyYW50UgZHcmFudHMSNQoGUm91dGVzGAIgAygLMh0uSmV0dHlOYXQu'
    'UGVlckFkdmVydGlzZWRSb3V0ZVIGUm91dGVzEiAKC0FjY291bnRQZWVyGAMgASgIUgtBY2NvdW'
    '50UGVlcg==');

@$core.Deprecated('Use routeSettingsDescriptor instead')
const RouteSettings$json = {
  '1': 'RouteSettings',
  '2': [
    {'1': 'SharedLANs', '3': 1, '4': 3, '5': 9, '10': 'SharedLANs'},
    {'1': 'AutoRoute', '3': 2, '4': 1, '5': 8, '10': 'AutoRoute'},
  ],
};

/// Descriptor for `RouteSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List routeSettingsDescriptor = $convert.base64Decode(
    'Cg1Sb3V0ZVNldHRpbmdzEh4KClNoYXJlZExBTnMYASADKAlSClNoYXJlZExBTnMSHAoJQXV0b1'
    'JvdXRlGAIgASgIUglBdXRvUm91dGU=');

@$core.Deprecated('Use routeStatusEntryDescriptor instead')
const RouteStatusEntry$json = {
  '1': 'RouteStatusEntry',
  '2': [
    {'1': 'PublicKey', '3': 1, '4': 1, '5': 9, '10': 'PublicKey'},
    {'1': 'PeerName', '3': 2, '4': 1, '5': 9, '10': 'PeerName'},
    {'1': 'Network', '3': 3, '4': 1, '5': 9, '10': 'Network'},
    {'1': 'GatewayIP', '3': 4, '4': 1, '5': 9, '10': 'GatewayIP'},
    {'1': 'Interface', '3': 5, '4': 1, '5': 9, '10': 'Interface'},
    {'1': 'Authorized', '3': 6, '4': 1, '5': 8, '10': 'Authorized'},
    {'1': 'Installed', '3': 7, '4': 1, '5': 8, '10': 'Installed'},
    {'1': 'State', '3': 8, '4': 1, '5': 9, '10': 'State'},
    {'1': 'Detail', '3': 9, '4': 1, '5': 9, '10': 'Detail'},
    {'1': 'UpdatedAt', '3': 10, '4': 1, '5': 9, '10': 'UpdatedAt'},
  ],
};

/// Descriptor for `RouteStatusEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List routeStatusEntryDescriptor = $convert.base64Decode(
    'ChBSb3V0ZVN0YXR1c0VudHJ5EhwKCVB1YmxpY0tleRgBIAEoCVIJUHVibGljS2V5EhoKCFBlZX'
    'JOYW1lGAIgASgJUghQZWVyTmFtZRIYCgdOZXR3b3JrGAMgASgJUgdOZXR3b3JrEhwKCUdhdGV3'
    'YXlJUBgEIAEoCVIJR2F0ZXdheUlQEhwKCUludGVyZmFjZRgFIAEoCVIJSW50ZXJmYWNlEh4KCk'
    'F1dGhvcml6ZWQYBiABKAhSCkF1dGhvcml6ZWQSHAoJSW5zdGFsbGVkGAcgASgIUglJbnN0YWxs'
    'ZWQSFAoFU3RhdGUYCCABKAlSBVN0YXRlEhYKBkRldGFpbBgJIAEoCVIGRGV0YWlsEhwKCVVwZG'
    'F0ZWRBdBgKIAEoCVIJVXBkYXRlZEF0');

@$core.Deprecated('Use routeStatusResponseDescriptor instead')
const RouteStatusResponse$json = {
  '1': 'RouteStatusResponse',
  '2': [
    {
      '1': 'Settings',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.RouteSettings',
      '10': 'Settings'
    },
    {
      '1': 'Routes',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.RouteStatusEntry',
      '10': 'Routes'
    },
    {'1': 'TunActive', '3': 3, '4': 1, '5': 8, '10': 'TunActive'},
    {'1': 'TunInterface', '3': 4, '4': 1, '5': 9, '10': 'TunInterface'},
    {'1': 'TunLocalIP', '3': 5, '4': 1, '5': 9, '10': 'TunLocalIP'},
  ],
};

/// Descriptor for `RouteStatusResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List routeStatusResponseDescriptor = $convert.base64Decode(
    'ChNSb3V0ZVN0YXR1c1Jlc3BvbnNlEjMKCFNldHRpbmdzGAEgASgLMhcuSmV0dHlOYXQuUm91dG'
    'VTZXR0aW5nc1IIU2V0dGluZ3MSMgoGUm91dGVzGAIgAygLMhouSmV0dHlOYXQuUm91dGVTdGF0'
    'dXNFbnRyeVIGUm91dGVzEhwKCVR1bkFjdGl2ZRgDIAEoCFIJVHVuQWN0aXZlEiIKDFR1bkludG'
    'VyZmFjZRgEIAEoCVIMVHVuSW50ZXJmYWNlEh4KClR1bkxvY2FsSVAYBSABKAlSClR1bkxvY2Fs'
    'SVA=');

@$core.Deprecated('Use setPeerPermissionRequestDescriptor instead')
const SetPeerPermissionRequest$json = {
  '1': 'SetPeerPermissionRequest',
  '2': [
    {'1': 'PublicKey', '3': 1, '4': 1, '5': 9, '10': 'PublicKey'},
    {'1': 'Capability', '3': 2, '4': 1, '5': 9, '10': 'Capability'},
    {'1': 'Network', '3': 3, '4': 1, '5': 9, '10': 'Network'},
    {'1': 'Protocol', '3': 4, '4': 1, '5': 9, '10': 'Protocol'},
    {'1': 'PortStart', '3': 5, '4': 1, '5': 13, '10': 'PortStart'},
    {'1': 'PortEnd', '3': 6, '4': 1, '5': 13, '10': 'PortEnd'},
    {'1': 'Remove', '3': 7, '4': 1, '5': 8, '10': 'Remove'},
  ],
};

/// Descriptor for `SetPeerPermissionRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setPeerPermissionRequestDescriptor = $convert.base64Decode(
    'ChhTZXRQZWVyUGVybWlzc2lvblJlcXVlc3QSHAoJUHVibGljS2V5GAEgASgJUglQdWJsaWNLZX'
    'kSHgoKQ2FwYWJpbGl0eRgCIAEoCVIKQ2FwYWJpbGl0eRIYCgdOZXR3b3JrGAMgASgJUgdOZXR3'
    'b3JrEhoKCFByb3RvY29sGAQgASgJUghQcm90b2NvbBIcCglQb3J0U3RhcnQYBSABKA1SCVBvcn'
    'RTdGFydBIYCgdQb3J0RW5kGAYgASgNUgdQb3J0RW5kEhYKBlJlbW92ZRgHIAEoCFIGUmVtb3Zl');

@$core.Deprecated('Use networkDiagnosticDTODescriptor instead')
const NetworkDiagnosticDTO$json = {
  '1': 'NetworkDiagnosticDTO',
  '2': [
    {'1': 'State', '3': 1, '4': 1, '5': 9, '10': 'State'},
    {'1': 'Reachable', '3': 2, '4': 1, '5': 8, '10': 'Reachable'},
    {'1': 'MappedAddr', '3': 3, '4': 1, '5': 9, '10': 'MappedAddr'},
    {'1': 'Mapping', '3': 4, '4': 1, '5': 9, '10': 'Mapping'},
    {'1': 'Filtering', '3': 5, '4': 1, '5': 9, '10': 'Filtering'},
    {'1': 'Server', '3': 6, '4': 1, '5': 9, '10': 'Server'},
    {'1': 'CheckedAt', '3': 7, '4': 1, '5': 9, '10': 'CheckedAt'},
    {'1': 'Detail', '3': 8, '4': 1, '5': 9, '10': 'Detail'},
    {'1': 'Scope', '3': 9, '4': 1, '5': 9, '10': 'Scope'},
  ],
};

/// Descriptor for `NetworkDiagnosticDTO`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List networkDiagnosticDTODescriptor = $convert.base64Decode(
    'ChROZXR3b3JrRGlhZ25vc3RpY0RUTxIUCgVTdGF0ZRgBIAEoCVIFU3RhdGUSHAoJUmVhY2hhYm'
    'xlGAIgASgIUglSZWFjaGFibGUSHgoKTWFwcGVkQWRkchgDIAEoCVIKTWFwcGVkQWRkchIYCgdN'
    'YXBwaW5nGAQgASgJUgdNYXBwaW5nEhwKCUZpbHRlcmluZxgFIAEoCVIJRmlsdGVyaW5nEhYKBl'
    'NlcnZlchgGIAEoCVIGU2VydmVyEhwKCUNoZWNrZWRBdBgHIAEoCVIJQ2hlY2tlZEF0EhYKBkRl'
    'dGFpbBgIIAEoCVIGRGV0YWlsEhQKBVNjb3BlGAkgASgJUgVTY29wZQ==');

@$core.Deprecated('Use connectRequestDescriptor instead')
const ConnectRequest$json = {
  '1': 'ConnectRequest',
  '2': [
    {'1': 'Target', '3': 1, '4': 1, '5': 9, '10': 'Target'},
    {
      '1': 'DiscoveryPublicKey',
      '3': 2,
      '4': 1,
      '5': 9,
      '10': 'DiscoveryPublicKey'
    },
    {'1': 'ExpectedPeerKey', '3': 3, '4': 1, '5': 9, '10': 'ExpectedPeerKey'},
  ],
};

/// Descriptor for `ConnectRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List connectRequestDescriptor = $convert.base64Decode(
    'Cg5Db25uZWN0UmVxdWVzdBIWCgZUYXJnZXQYASABKAlSBlRhcmdldBIuChJEaXNjb3ZlcnlQdW'
    'JsaWNLZXkYAiABKAlSEkRpc2NvdmVyeVB1YmxpY0tleRIoCg9FeHBlY3RlZFBlZXJLZXkYAyAB'
    'KAlSD0V4cGVjdGVkUGVlcktleQ==');

@$core.Deprecated('Use discoveryPreferencesDescriptor instead')
const DiscoveryPreferences$json = {
  '1': 'DiscoveryPreferences',
  '2': [
    {'1': 'PreferIPv6', '3': 1, '4': 1, '5': 8, '10': 'PreferIPv6'},
  ],
};

/// Descriptor for `DiscoveryPreferences`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List discoveryPreferencesDescriptor = $convert.base64Decode(
    'ChREaXNjb3ZlcnlQcmVmZXJlbmNlcxIeCgpQcmVmZXJJUHY2GAEgASgIUgpQcmVmZXJJUHY2');

@$core.Deprecated('Use localTopologyDescriptor instead')
const LocalTopology$json = {
  '1': 'LocalTopology',
  '2': [
    {
      '1': 'Nodes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.LocalTopology.NodesEntry',
      '10': 'Nodes'
    },
    {'1': 'Partial', '3': 2, '4': 1, '5': 8, '10': 'Partial'},
  ],
  '3': [LocalTopology_NodesEntry$json],
};

@$core.Deprecated('Use localTopologyDescriptor instead')
const LocalTopology_NodesEntry$json = {
  '1': 'NodesEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {
      '1': 'value',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.TopologyLinks',
      '10': 'value'
    },
  ],
  '7': {'7': true},
};

/// Descriptor for `LocalTopology`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List localTopologyDescriptor = $convert.base64Decode(
    'Cg1Mb2NhbFRvcG9sb2d5EjgKBU5vZGVzGAEgAygLMiIuSmV0dHlOYXQuTG9jYWxUb3BvbG9neS'
    '5Ob2Rlc0VudHJ5UgVOb2RlcxIYCgdQYXJ0aWFsGAIgASgIUgdQYXJ0aWFsGlEKCk5vZGVzRW50'
    'cnkSEAoDa2V5GAEgASgJUgNrZXkSLQoFdmFsdWUYAiABKAsyFy5KZXR0eU5hdC5Ub3BvbG9neU'
    'xpbmtzUgV2YWx1ZToCOAE=');

@$core.Deprecated('Use topologyLinksDescriptor instead')
const TopologyLinks$json = {
  '1': 'TopologyLinks',
  '2': [
    {
      '1': 'diagnostic',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.NetworkDiagnosticDTO',
      '10': 'diagnostic'
    },
    {'1': 'Peers', '3': 1, '4': 3, '5': 9, '10': 'Peers'},
    {
      '1': 'Relay',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.TopologyLinks.RelayEntry',
      '10': 'Relay'
    },
  ],
  '3': [TopologyLinks_RelayEntry$json],
};

@$core.Deprecated('Use topologyLinksDescriptor instead')
const TopologyLinks_RelayEntry$json = {
  '1': 'RelayEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `TopologyLinks`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List topologyLinksDescriptor = $convert.base64Decode(
    'Cg1Ub3BvbG9neUxpbmtzEj4KCmRpYWdub3N0aWMYAyABKAsyHi5KZXR0eU5hdC5OZXR3b3JrRG'
    'lhZ25vc3RpY0RUT1IKZGlhZ25vc3RpYxIUCgVQZWVycxgBIAMoCVIFUGVlcnMSOAoFUmVsYXkY'
    'AiADKAsyIi5KZXR0eU5hdC5Ub3BvbG9neUxpbmtzLlJlbGF5RW50cnlSBVJlbGF5GjgKClJlbG'
    'F5RW50cnkSEAoDa2V5GAEgASgJUgNrZXkSFAoFdmFsdWUYAiABKAlSBXZhbHVlOgI4AQ==');

@$core.Deprecated('Use connEventDescriptor instead')
const ConnEvent$json = {
  '1': 'ConnEvent',
  '2': [
    {'1': 'corr_id', '3': 1, '4': 1, '5': 9, '10': 'corrId'},
    {'1': 'conn_id', '3': 2, '4': 1, '5': 9, '10': 'connId'},
    {'1': 'remote_addr', '3': 3, '4': 1, '5': 9, '10': 'remoteAddr'},
    {
      '1': 'meta',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.ConnEvent.MetaEntry',
      '10': 'meta'
    },
    {
      '1': 'expires_at_unix_ms',
      '3': 5,
      '4': 1,
      '5': 3,
      '10': 'expiresAtUnixMs'
    },
    {'1': 'closed', '3': 6, '4': 1, '5': 8, '10': 'closed'},
  ],
  '3': [ConnEvent_MetaEntry$json],
};

@$core.Deprecated('Use connEventDescriptor instead')
const ConnEvent_MetaEntry$json = {
  '1': 'MetaEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `ConnEvent`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List connEventDescriptor = $convert.base64Decode(
    'CglDb25uRXZlbnQSFwoHY29ycl9pZBgBIAEoCVIGY29ycklkEhcKB2Nvbm5faWQYAiABKAlSBm'
    'Nvbm5JZBIfCgtyZW1vdGVfYWRkchgDIAEoCVIKcmVtb3RlQWRkchIxCgRtZXRhGAQgAygLMh0u'
    'SmV0dHlOYXQuQ29ubkV2ZW50Lk1ldGFFbnRyeVIEbWV0YRIrChJleHBpcmVzX2F0X3VuaXhfbX'
    'MYBSABKANSD2V4cGlyZXNBdFVuaXhNcxIWCgZjbG9zZWQYBiABKAhSBmNsb3NlZBo3CglNZXRh'
    'RW50cnkSEAoDa2V5GAEgASgJUgNrZXkSFAoFdmFsdWUYAiABKAlSBXZhbHVlOgI4AQ==');

@$core.Deprecated('Use decisionDescriptor instead')
const Decision$json = {
  '1': 'Decision',
  '2': [
    {'1': 'corr_id', '3': 1, '4': 1, '5': 9, '10': 'corrId'},
    {'1': 'allow', '3': 2, '4': 1, '5': 8, '10': 'allow'},
    {'1': 'write', '3': 3, '4': 1, '5': 8, '10': 'write'},
    {'1': 'reason', '3': 4, '4': 1, '5': 9, '10': 'reason'},
  ],
};

/// Descriptor for `Decision`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List decisionDescriptor = $convert.base64Decode(
    'CghEZWNpc2lvbhIXCgdjb3JyX2lkGAEgASgJUgZjb3JySWQSFAoFYWxsb3cYAiABKAhSBWFsbG'
    '93EhQKBXdyaXRlGAMgASgIUgV3cml0ZRIWCgZyZWFzb24YBCABKAlSBnJlYXNvbg==');

@$core.Deprecated('Use setPeerBlockRequestDescriptor instead')
const SetPeerBlockRequest$json = {
  '1': 'SetPeerBlockRequest',
  '2': [
    {'1': 'public_key', '3': 1, '4': 1, '5': 9, '10': 'publicKey'},
    {'1': 'label', '3': 2, '4': 1, '5': 9, '10': 'label'},
    {'1': 'remove', '3': 3, '4': 1, '5': 8, '10': 'remove'},
    {'1': 'temporary', '3': 4, '4': 1, '5': 8, '10': 'temporary'},
  ],
};

/// Descriptor for `SetPeerBlockRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setPeerBlockRequestDescriptor = $convert.base64Decode(
    'ChNTZXRQZWVyQmxvY2tSZXF1ZXN0Eh0KCnB1YmxpY19rZXkYASABKAlSCXB1YmxpY0tleRIUCg'
    'VsYWJlbBgCIAEoCVIFbGFiZWwSFgoGcmVtb3ZlGAMgASgIUgZyZW1vdmUSHAoJdGVtcG9yYXJ5'
    'GAQgASgIUgl0ZW1wb3Jhcnk=');

@$core.Deprecated('Use peerBlacklistDescriptor instead')
const PeerBlacklist$json = {
  '1': 'PeerBlacklist',
  '2': [
    {
      '1': 'peers',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.PeerBlacklist.PeersEntry',
      '10': 'peers'
    },
  ],
  '3': [PeerBlacklist_PeersEntry$json],
};

@$core.Deprecated('Use peerBlacklistDescriptor instead')
const PeerBlacklist_PeersEntry$json = {
  '1': 'PeersEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `PeerBlacklist`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List peerBlacklistDescriptor = $convert.base64Decode(
    'Cg1QZWVyQmxhY2tsaXN0EjgKBXBlZXJzGAEgAygLMiIuSmV0dHlOYXQuUGVlckJsYWNrbGlzdC'
    '5QZWVyc0VudHJ5UgVwZWVycxo4CgpQZWVyc0VudHJ5EhAKA2tleRgBIAEoCVIDa2V5EhQKBXZh'
    'bHVlGAIgASgJUgV2YWx1ZToCOAE=');

@$core.Deprecated('Use peerTrafficRequestDescriptor instead')
const PeerTrafficRequest$json = {
  '1': 'PeerTrafficRequest',
  '2': [
    {'1': 'public_key', '3': 1, '4': 1, '5': 9, '10': 'publicKey'},
  ],
};

/// Descriptor for `PeerTrafficRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List peerTrafficRequestDescriptor =
    $convert.base64Decode(
        'ChJQZWVyVHJhZmZpY1JlcXVlc3QSHQoKcHVibGljX2tleRgBIAEoCVIJcHVibGljS2V5');

@$core.Deprecated('Use peerTrafficDescriptor instead')
const PeerTraffic$json = {
  '1': 'PeerTraffic',
  '2': [
    {'1': 'bytes_sent', '3': 1, '4': 1, '5': 4, '10': 'bytesSent'},
    {'1': 'bytes_received', '3': 2, '4': 1, '5': 4, '10': 'bytesReceived'},
    {'1': 'loss_rate', '3': 3, '4': 1, '5': 1, '10': 'lossRate'},
  ],
};

/// Descriptor for `PeerTraffic`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List peerTrafficDescriptor = $convert.base64Decode(
    'CgtQZWVyVHJhZmZpYxIdCgpieXRlc19zZW50GAEgASgEUglieXRlc1NlbnQSJQoOYnl0ZXNfcm'
    'VjZWl2ZWQYAiABKARSDWJ5dGVzUmVjZWl2ZWQSGwoJbG9zc19yYXRlGAMgASgBUghsb3NzUmF0'
    'ZQ==');

@$core.Deprecated('Use forwardBlockedAddressesDescriptor instead')
const ForwardBlockedAddresses$json = {
  '1': 'ForwardBlockedAddresses',
  '2': [
    {'1': 'Addresses', '3': 1, '4': 3, '5': 9, '10': 'Addresses'},
  ],
};

/// Descriptor for `ForwardBlockedAddresses`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List forwardBlockedAddressesDescriptor =
    $convert.base64Decode(
        'ChdGb3J3YXJkQmxvY2tlZEFkZHJlc3NlcxIcCglBZGRyZXNzZXMYASADKAlSCUFkZHJlc3Nlcw'
        '==');

@$core.Deprecated('Use tunDirectRuleStatusDescriptor instead')
const TunDirectRuleStatus$json = {
  '1': 'TunDirectRuleStatus',
  '2': [
    {'1': 'Name', '3': 1, '4': 1, '5': 9, '10': 'Name'},
    {'1': 'DisplayName', '3': 2, '4': 1, '5': 9, '10': 'DisplayName'},
    {'1': 'Protocol', '3': 3, '4': 1, '5': 9, '10': 'Protocol'},
    {'1': 'LocalPort', '3': 4, '4': 1, '5': 9, '10': 'LocalPort'},
    {'1': 'RemoteAddress', '3': 5, '4': 1, '5': 9, '10': 'RemoteAddress'},
    {'1': 'State', '3': 6, '4': 1, '5': 9, '10': 'State'},
    {'1': 'Detail', '3': 7, '4': 1, '5': 9, '10': 'Detail'},
    {'1': 'Exists', '3': 8, '4': 1, '5': 8, '10': 'Exists'},
    {'1': 'Enabled', '3': 9, '4': 1, '5': 8, '10': 'Enabled'},
    {'1': 'Matches', '3': 10, '4': 1, '5': 8, '10': 'Matches'},
  ],
};

/// Descriptor for `TunDirectRuleStatus`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tunDirectRuleStatusDescriptor = $convert.base64Decode(
    'ChNUdW5EaXJlY3RSdWxlU3RhdHVzEhIKBE5hbWUYASABKAlSBE5hbWUSIAoLRGlzcGxheU5hbW'
    'UYAiABKAlSC0Rpc3BsYXlOYW1lEhoKCFByb3RvY29sGAMgASgJUghQcm90b2NvbBIcCglMb2Nh'
    'bFBvcnQYBCABKAlSCUxvY2FsUG9ydBIkCg1SZW1vdGVBZGRyZXNzGAUgASgJUg1SZW1vdGVBZG'
    'RyZXNzEhQKBVN0YXRlGAYgASgJUgVTdGF0ZRIWCgZEZXRhaWwYByABKAlSBkRldGFpbBIWCgZF'
    'eGlzdHMYCCABKAhSBkV4aXN0cxIYCgdFbmFibGVkGAkgASgIUgdFbmFibGVkEhgKB01hdGNoZX'
    'MYCiABKAhSB01hdGNoZXM=');

@$core.Deprecated('Use tunDirectPeerDescriptor instead')
const TunDirectPeer$json = {
  '1': 'TunDirectPeer',
  '2': [
    {'1': 'PeerName', '3': 1, '4': 1, '5': 9, '10': 'PeerName'},
    {'1': 'Interface', '3': 2, '4': 1, '5': 9, '10': 'Interface'},
    {'1': 'LocalIP', '3': 3, '4': 1, '5': 9, '10': 'LocalIP'},
    {'1': 'RemoteIP', '3': 4, '4': 1, '5': 9, '10': 'RemoteIP'},
    {'1': 'CIDR', '3': 5, '4': 1, '5': 9, '10': 'CIDR'},
    {'1': 'Active', '3': 6, '4': 1, '5': 8, '10': 'Active'},
  ],
};

/// Descriptor for `TunDirectPeer`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tunDirectPeerDescriptor = $convert.base64Decode(
    'Cg1UdW5EaXJlY3RQZWVyEhoKCFBlZXJOYW1lGAEgASgJUghQZWVyTmFtZRIcCglJbnRlcmZhY2'
    'UYAiABKAlSCUludGVyZmFjZRIYCgdMb2NhbElQGAMgASgJUgdMb2NhbElQEhoKCFJlbW90ZUlQ'
    'GAQgASgJUghSZW1vdGVJUBISCgRDSURSGAUgASgJUgRDSURSEhYKBkFjdGl2ZRgGIAEoCFIGQW'
    'N0aXZl');

@$core.Deprecated('Use tunDirectBlockConflictDescriptor instead')
const TunDirectBlockConflict$json = {
  '1': 'TunDirectBlockConflict',
  '2': [
    {'1': 'Name', '3': 1, '4': 1, '5': 9, '10': 'Name'},
    {'1': 'DisplayName', '3': 2, '4': 1, '5': 9, '10': 'DisplayName'},
    {'1': 'Program', '3': 3, '4': 1, '5': 9, '10': 'Program'},
    {'1': 'Protocol', '3': 4, '4': 1, '5': 9, '10': 'Protocol'},
    {'1': 'LocalPort', '3': 5, '4': 1, '5': 9, '10': 'LocalPort'},
    {'1': 'RemoteAddress', '3': 6, '4': 1, '5': 9, '10': 'RemoteAddress'},
    {'1': 'Profile', '3': 7, '4': 1, '5': 9, '10': 'Profile'},
    {'1': 'Enabled', '3': 8, '4': 1, '5': 8, '10': 'Enabled'},
    {'1': 'Detail', '3': 9, '4': 1, '5': 9, '10': 'Detail'},
  ],
};

/// Descriptor for `TunDirectBlockConflict`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tunDirectBlockConflictDescriptor = $convert.base64Decode(
    'ChZUdW5EaXJlY3RCbG9ja0NvbmZsaWN0EhIKBE5hbWUYASABKAlSBE5hbWUSIAoLRGlzcGxheU'
    '5hbWUYAiABKAlSC0Rpc3BsYXlOYW1lEhgKB1Byb2dyYW0YAyABKAlSB1Byb2dyYW0SGgoIUHJv'
    'dG9jb2wYBCABKAlSCFByb3RvY29sEhwKCUxvY2FsUG9ydBgFIAEoCVIJTG9jYWxQb3J0EiQKDV'
    'JlbW90ZUFkZHJlc3MYBiABKAlSDVJlbW90ZUFkZHJlc3MSGAoHUHJvZmlsZRgHIAEoCVIHUHJv'
    'ZmlsZRIYCgdFbmFibGVkGAggASgIUgdFbmFibGVkEhYKBkRldGFpbBgJIAEoCVIGRGV0YWls');

@$core.Deprecated('Use tunDirectListenerDescriptor instead')
const TunDirectListener$json = {
  '1': 'TunDirectListener',
  '2': [
    {'1': 'Protocol', '3': 1, '4': 1, '5': 9, '10': 'Protocol'},
    {'1': 'Address', '3': 2, '4': 1, '5': 9, '10': 'Address'},
    {'1': 'Port', '3': 3, '4': 1, '5': 13, '10': 'Port'},
    {'1': 'ProcessName', '3': 4, '4': 1, '5': 9, '10': 'ProcessName'},
    {'1': 'ProcessID', '3': 5, '4': 1, '5': 13, '10': 'ProcessID'},
    {'1': 'LoopbackOnly', '3': 6, '4': 1, '5': 8, '10': 'LoopbackOnly'},
  ],
};

/// Descriptor for `TunDirectListener`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tunDirectListenerDescriptor = $convert.base64Decode(
    'ChFUdW5EaXJlY3RMaXN0ZW5lchIaCghQcm90b2NvbBgBIAEoCVIIUHJvdG9jb2wSGAoHQWRkcm'
    'VzcxgCIAEoCVIHQWRkcmVzcxISCgRQb3J0GAMgASgNUgRQb3J0EiAKC1Byb2Nlc3NOYW1lGAQg'
    'ASgJUgtQcm9jZXNzTmFtZRIcCglQcm9jZXNzSUQYBSABKA1SCVByb2Nlc3NJRBIiCgxMb29wYm'
    'Fja09ubHkYBiABKAhSDExvb3BiYWNrT25seQ==');

@$core.Deprecated('Use tunDirectStatusResponseDescriptor instead')
const TunDirectStatusResponse$json = {
  '1': 'TunDirectStatusResponse',
  '2': [
    {'1': 'Platform', '3': 1, '4': 1, '5': 9, '10': 'Platform'},
    {'1': 'Supported', '3': 2, '4': 1, '5': 8, '10': 'Supported'},
    {'1': 'TunEnabled', '3': 3, '4': 1, '5': 8, '10': 'TunEnabled'},
    {
      '1': 'Peers',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.TunDirectPeer',
      '10': 'Peers'
    },
    {
      '1': 'Rules',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.TunDirectRuleStatus',
      '10': 'Rules'
    },
    {'1': 'RuleState', '3': 6, '4': 1, '5': 9, '10': 'RuleState'},
    {'1': 'RuleDetail', '3': 7, '4': 1, '5': 9, '10': 'RuleDetail'},
    {
      '1': 'BlockConflicts',
      '3': 8,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.TunDirectBlockConflict',
      '10': 'BlockConflicts'
    },
    {
      '1': 'LoopbackListeners',
      '3': 9,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.TunDirectListener',
      '10': 'LoopbackListeners'
    },
    {
      '1': 'ExposedListeners',
      '3': 10,
      '4': 3,
      '5': 11,
      '6': '.JettyNat.TunDirectListener',
      '10': 'ExposedListeners'
    },
    {'1': 'State', '3': 11, '4': 1, '5': 9, '10': 'State'},
    {'1': 'Summary', '3': 12, '4': 1, '5': 9, '10': 'Summary'},
    {'1': 'CheckedAt', '3': 13, '4': 1, '5': 9, '10': 'CheckedAt'},
    {'1': 'RemoteVerified', '3': 14, '4': 1, '5': 8, '10': 'RemoteVerified'},
    {'1': 'Notice', '3': 15, '4': 1, '5': 9, '10': 'Notice'},
  ],
};

/// Descriptor for `TunDirectStatusResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tunDirectStatusResponseDescriptor = $convert.base64Decode(
    'ChdUdW5EaXJlY3RTdGF0dXNSZXNwb25zZRIaCghQbGF0Zm9ybRgBIAEoCVIIUGxhdGZvcm0SHA'
    'oJU3VwcG9ydGVkGAIgASgIUglTdXBwb3J0ZWQSHgoKVHVuRW5hYmxlZBgDIAEoCFIKVHVuRW5h'
    'YmxlZBItCgVQZWVycxgEIAMoCzIXLkpldHR5TmF0LlR1bkRpcmVjdFBlZXJSBVBlZXJzEjMKBV'
    'J1bGVzGAUgAygLMh0uSmV0dHlOYXQuVHVuRGlyZWN0UnVsZVN0YXR1c1IFUnVsZXMSHAoJUnVs'
    'ZVN0YXRlGAYgASgJUglSdWxlU3RhdGUSHgoKUnVsZURldGFpbBgHIAEoCVIKUnVsZURldGFpbB'
    'JICg5CbG9ja0NvbmZsaWN0cxgIIAMoCzIgLkpldHR5TmF0LlR1bkRpcmVjdEJsb2NrQ29uZmxp'
    'Y3RSDkJsb2NrQ29uZmxpY3RzEkkKEUxvb3BiYWNrTGlzdGVuZXJzGAkgAygLMhsuSmV0dHlOYX'
    'QuVHVuRGlyZWN0TGlzdGVuZXJSEUxvb3BiYWNrTGlzdGVuZXJzEkcKEEV4cG9zZWRMaXN0ZW5l'
    'cnMYCiADKAsyGy5KZXR0eU5hdC5UdW5EaXJlY3RMaXN0ZW5lclIQRXhwb3NlZExpc3RlbmVycx'
    'IUCgVTdGF0ZRgLIAEoCVIFU3RhdGUSGAoHU3VtbWFyeRgMIAEoCVIHU3VtbWFyeRIcCglDaGVj'
    'a2VkQXQYDSABKAlSCUNoZWNrZWRBdBImCg5SZW1vdGVWZXJpZmllZBgOIAEoCFIOUmVtb3RlVm'
    'VyaWZpZWQSFgoGTm90aWNlGA8gASgJUgZOb3RpY2U=');

@$core.Deprecated('Use repairTunDirectRequestDescriptor instead')
const RepairTunDirectRequest$json = {
  '1': 'RepairTunDirectRequest',
  '2': [
    {
      '1': 'ConfirmDisableBlockConflicts',
      '3': 1,
      '4': 1,
      '5': 8,
      '10': 'ConfirmDisableBlockConflicts'
    },
    {
      '1': 'DisableBlockRuleNames',
      '3': 2,
      '4': 3,
      '5': 9,
      '10': 'DisableBlockRuleNames'
    },
  ],
};

/// Descriptor for `RepairTunDirectRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List repairTunDirectRequestDescriptor = $convert.base64Decode(
    'ChZSZXBhaXJUdW5EaXJlY3RSZXF1ZXN0EkIKHENvbmZpcm1EaXNhYmxlQmxvY2tDb25mbGljdH'
    'MYASABKAhSHENvbmZpcm1EaXNhYmxlQmxvY2tDb25mbGljdHMSNAoVRGlzYWJsZUJsb2NrUnVs'
    'ZU5hbWVzGAIgAygJUhVEaXNhYmxlQmxvY2tSdWxlTmFtZXM=');

@$core.Deprecated('Use repairTunDirectResponseDescriptor instead')
const RepairTunDirectResponse$json = {
  '1': 'RepairTunDirectResponse',
  '2': [
    {'1': 'Success', '3': 1, '4': 1, '5': 8, '10': 'Success'},
    {'1': 'Message', '3': 2, '4': 1, '5': 9, '10': 'Message'},
    {
      '1': 'Status',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.JettyNat.TunDirectStatusResponse',
      '10': 'Status'
    },
    {
      '1': 'DisabledBlockRules',
      '3': 4,
      '4': 3,
      '5': 9,
      '10': 'DisabledBlockRules'
    },
  ],
};

/// Descriptor for `RepairTunDirectResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List repairTunDirectResponseDescriptor = $convert.base64Decode(
    'ChdSZXBhaXJUdW5EaXJlY3RSZXNwb25zZRIYCgdTdWNjZXNzGAEgASgIUgdTdWNjZXNzEhgKB0'
    '1lc3NhZ2UYAiABKAlSB01lc3NhZ2USOQoGU3RhdHVzGAMgASgLMiEuSmV0dHlOYXQuVHVuRGly'
    'ZWN0U3RhdHVzUmVzcG9uc2VSBlN0YXR1cxIuChJEaXNhYmxlZEJsb2NrUnVsZXMYBCADKAlSEk'
    'Rpc2FibGVkQmxvY2tSdWxlcw==');
