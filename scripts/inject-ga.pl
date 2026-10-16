#!/usr/bin/env perl
# Injects the Google Analytics 4 gtag.js snippet into every HTML page in the
# site that does not already load gtag.js. Idempotent: pages that already
# contain a gtag.js loader (or this measurement ID) are left untouched, so it
# is safe to run on every push. Run from the repo root:  perl scripts/inject-ga.pl
use strict;
use warnings;
use File::Find;

my $GA_ID = 'G-K9FP6YZ4YM';

my @snippet = (
  '<!-- Google tag (gtag.js) -->',
  qq{<script async src="https://www.googletagmanager.com/gtag/js?id=$GA_ID"></script>},
  '<script>',
  '  window.dataLayer = window.dataLayer || [];',
  '  function gtag(){dataLayer.push(arguments);}',
  q{  gtag('js', new Date());},
  '',
  qq{  gtag('config', '$GA_ID');},
  '</script>',
);

my @files;
find(
  {
    wanted => sub {
      if (-d $_ && /^(\.git|\.github|node_modules)$/) { $File::Find::prune = 1; return; }
      push @files, $File::Find::name if -f $_ && /\.html?$/i;
    },
    no_chdir => 0,
  },
  '.'
);

my $changed = 0;
for my $file (sort @files) {
  open my $in, '<:raw', $file or die "Cannot read $file: $!";
  my $html = do { local $/; <$in> };
  close $in;

  # Already tracked (hand-added snippet, GTM-loaded gtag, or a previous run).
  next if $html =~ m{googletagmanager\.com/gtag/js|\Q$GA_ID\E}i;

  my $eol   = $html =~ /\r\n/ ? "\r\n" : "\n";
  my $block = $eol . join($eol, @snippet);

  # Prefer right after <meta charset> (keeps charset within the first 1024
  # bytes), otherwise right after the opening <head> tag.
  my ($head) = $html =~ m{(<head\b[^>]*>.*?</head\s*>)}is;
  unless (defined $head) {
    warn "SKIP (no <head>): $file\n";
    next;
  }
  my $new_head = $head;
  $new_head =~ s{(<meta\s[^>]*charset\s*=[^>]*>)}{$1$block}i
    or $new_head =~ s{(<head\b[^>]*>)}{$1$block}i;

  substr($html, index($html, $head), length $head) = $new_head;

  open my $out, '>:raw', $file or die "Cannot write $file: $!";
  print $out $html;
  close $out;
  print "Injected GA4 into $file\n";
  $changed++;
}

print "Done: $changed file(s) updated.\n";
