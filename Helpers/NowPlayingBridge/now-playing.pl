#!/usr/bin/perl
# Loads NowPlayingBridge into this Apple-signed perl process and starts streaming.
use strict;
use warnings;
use DynaLoader;

my $library = shift @ARGV or die "usage: now-playing.pl <NowPlayingBridge.dylib>\n";
my $handle = DynaLoader::dl_load_file($library, 0) or die DynaLoader::dl_error() . "\n";
my $symbol = DynaLoader::dl_find_symbol($handle, "notchos_stream") or die "notchos_stream not found\n";
DynaLoader::dl_install_xsub("main::stream", $symbol);
main::stream();
