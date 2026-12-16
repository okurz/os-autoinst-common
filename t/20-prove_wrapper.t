#!/usr/bin/perl
# Copyright SUSE LLC
# SPDX-License-Identifier: GPL-2.0-or-later

use Test::Most;
use File::Path qw(make_path);
use File::Temp qw(tempdir);
use FindBin qw($Bin);

my $wrapper = "$Bin/../tools/prove_wrapper";

sub run_wrapper {
    my (%args) = @_;
    my $dir = tempdir(CLEANUP => 1);
    make_path("$dir/t");
    open my $handle, '>', "$dir/t/01-test.t" or die "Cannot write test file: $!";
    print {$handle} "use Test::More;\nok(1, 'passes');\n$args{body}\ndone_testing();\n";
    close $handle;
    my $command = join ' ', ($args{env} // ()), $wrapper, '--no-unbuffer', ($args{args} // ()), '-r', $dir;
    my $output = qx{$command 2>&1};
    return ($? >> 8, $output);
}

my $noise = q{print STDERR "unexpected noise\n";};

my ($exit, $output) = run_wrapper(body => $noise);
is $exit, 1, 'unhandled output fails the check';
like $output, qr/not ok - unhandled output found:\nunexpected noise/, 'unhandled output is reported';

($exit, $output) = run_wrapper(body => $noise, env => 'TEST_VERBOSE=1');
is $exit, 0, 'TEST_VERBOSE=1 skips the check';

($exit, $output) = run_wrapper(body => $noise, env => 'TEST_VERBOSE=0');
is $exit, 1, 'TEST_VERBOSE=0 keeps the check';

($exit, $output) = run_wrapper(body => $noise, args => '-v');
is $exit, 0, 'a verbose prove argument skips the check';

($exit, $output) = run_wrapper(body => q{print STDERR "\e[1m\r\n";});
is $exit, 0, 'ANSI escapes and carriage returns are ignored';

($exit, $output) = run_wrapper(body => q{});
is $exit, 0, 'clean output passes';
like $output, qr/ok - no unhandled output found/, 'success is reported';

done_testing();
