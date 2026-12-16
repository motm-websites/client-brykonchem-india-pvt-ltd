#!/usr/bin/env perl
# Guards the "one search = one page" structure of /pseo-pages/ against the
# publishing tool. Runs FIRST in the site pipeline, before fix-pseo-pages.pl.
#
#  1. Forwards stay forwards. Every slug in pseo-pages/forwards.json (slug =>
#     KEEP slug, "" = the guides hub) is rewritten as a forwarding page if the
#     tool re-published it. A page carrying the <!-- pseo-forward --> marker but
#     missing from forwards.json is added to it.
#  2. New pages. A page not yet in pseo-pages/registry.json is checked:
#     - out of scope (a topic in ProcessClean.pm @OUT_OF_SCOPE, empty by
#       default) => forwarded to the hub;
#     - same primary keyword as an existing guide => forwarded to that guide;
#     - otherwise accepted and recorded in the registry. A WARN is logged when
#       its topic matches none of the product families in Products.pm, so
#       someone can check it before it gets a products box.
#  3. Re-published guides keep their dateModified: if the page lost it (or it
#     went backwards), the registry's date is put back. Brand suffix, CTA,
#     WhatsApp/call buttons and the Related block are restored by
#     fix-pseo-pages.pl, which runs next; anything missing is logged here.
#  4. index.json lists only real guides, once each.
#
# Idempotent: a second run changes nothing. Run from the repo root:
#   perl scripts/guard-pseo.pl
use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use ProcessClean qw(
  $PSEO_DIR $BRAND slurp spew json_decode json_encode load_forwards
  save_forwards load_index save_index page_info primary_keyword
  out_of_scope_topic forward_page is_forward ymd strip_tags decode_entities
);
use Products qw(topic_products);

my $REGISTRY = "$PSEO_DIR/registry.json";
my @log;
sub note { my $m = shift; push @log, $m; print "$m\n" }

my $fw  = load_forwards();
my $reg = -f $REGISTRY ? json_decode(slurp($REGISTRY)) : {};
my $idx = load_index();
my %idx_kw = map { (($_->{slug} // '') => ($_->{keyword} // $_->{title} // '')) } @$idx;

opendir my $dh, $PSEO_DIR or die "Cannot open $PSEO_DIR: $!";
my @slugs = sort map { /^(.+)\.html$/ ? $1 : () } grep { $_ ne 'index.html' } readdir $dh;
closedir $dh;

my %html = map { ($_ => slurp("$PSEO_DIR/$_.html")) } @slugs;

sub keep_title {
  my ($keep) = @_;
  return 'Process Cleaning &amp; Hygiene Guides' unless $keep;
  return $keep unless defined $html{$keep};
  my $i = page_info($html{$keep});
  return $i->{h1} || $keep;
}

sub make_forward {
  my ($slug, $keep, $why) = @_;
  $fw->{$slug} = $keep;
  $html{$slug} = forward_page($keep, keep_title($keep));
  spew("$PSEO_DIR/$slug.html", $html{$slug});
  delete $reg->{$slug};
  note("FORWARD $slug -> " . ($keep || 'guides hub') . " ($why)");
}

# 1a. Marker pages missing from forwards.json
for my $slug (@slugs) {
  next if exists $fw->{$slug} || !is_forward($html{$slug});
  my ($canon) = $html{$slug} =~ m{<link\s+rel="canonical"\s+href="[^"]*/$PSEO_DIR/([a-z0-9-]+)\.html"}i;
  $fw->{$slug} = $canon // '';
  note("RECORD existing forward $slug -> " . ($canon || 'guides hub'));
}

# 1b. Forwards re-published by the tool
for my $slug (sort keys %$fw) {
  my $keep = $fw->{$slug};
  if ($keep ne '' && (exists $fw->{$keep} || !defined $html{$keep})) {
    # The KEEP page itself went away or became a forward: follow it, else hub.
    my $seen = 0;
    $keep = $fw->{$keep} while $keep ne '' && exists $fw->{$keep} && $seen++ < 10;
    $keep = '' if $keep ne '' && !defined $html{$keep};
    $fw->{$slug} = $keep;
    note("RETARGET forward $slug -> " . ($keep || 'guides hub'));
  }
  next unless defined $html{$slug};
  my $want = forward_page($keep, keep_title($keep));
  if ($html{$slug} ne $want) {
    my $was = is_forward($html{$slug}) ? 'refreshed' : 're-published by the tool, restored';
    $html{$slug} = $want;
    spew("$PSEO_DIR/$slug.html", $want);
    note("RESTORE forward $slug ($was)");
  }
}
# Forwards whose file is gone are dropped from the map.
for my $slug (sort keys %$fw) {
  next if defined $html{$slug};
  delete $fw->{$slug};
  note("DROP forward $slug (file removed)");
}

# 2. New pages
my @real = grep { !exists $fw->{$_} } @slugs;
my %kw_owner;
for my $slug (grep { exists $reg->{$_} } @real) {
  my $i = page_info($html{$slug});
  $kw_owner{$_} //= $slug for grep { $_ ne '' } map { primary_keyword($_) }
    ($reg->{$slug}{keyword} // ''), $i->{h1}, $i->{title};
}
for my $slug (grep { !exists $reg->{$_} } @real) {
  my $i = page_info($html{$slug});
  my $text = join ' ', $slug =~ s/-/ /gr, $i->{title}, $i->{h1}, $i->{desc}, $idx_kw{$slug} // '';
  if (my $topic = out_of_scope_topic($text)) {
    make_forward($slug, '', "out of scope: $topic");
    next;
  }
  my $kw = primary_keyword($idx_kw{$slug} || $i->{h1} || $i->{title});
  my ($dup) = grep { defined } map { $kw_owner{$_} } grep { $_ ne '' }
    $kw, primary_keyword($i->{h1}), primary_keyword($i->{title});
  if ($dup && $dup ne $slug) {
    make_forward($slug, $dup, "same primary keyword as $dup: '$kw'");
    next;
  }
  $reg->{$slug} = { keyword => $kw, dateModified => ymd($i->{dateModified} || $i->{datePublished}) };
  $kw_owner{$kw} //= $slug;
  note("ACCEPT new guide $slug (keyword '$kw')");
  note("WARN $slug: topic matches no product family (no products box; check the page)")
    unless topic_products(join ' ', $slug, $i->{title}, $i->{h1});
}

# 3. Re-published guides
for my $slug (grep { !exists $fw->{$_} && exists $reg->{$_} } @slugs) {
  my $h = $html{$slug};
  my $i = page_info($h);
  my $known = $reg->{$slug}{dateModified} // '';
  my $have  = ymd($i->{dateModified});
  if ($known && (!$have || $have lt $known)) {
    if ($h =~ s/("dateModified"\s*:\s*")[^"]*(")/$1$known$2/) {
    } elsif ($h !~ s/("datePublished"\s*:\s*"[^"]*")/$1,"dateModified":"$known"/) {
      note("WARN $slug: no Article dates to restore dateModified into");
    }
    if ($h ne $html{$slug}) {
      $html{$slug} = $h;
      spew("$PSEO_DIR/$slug.html", $h);
      note("RESTORE dateModified $known on $slug" . ($have ? " (page had $have)" : ''));
    }
  } elsif ($have && $have gt $known) {
    $reg->{$slug}{dateModified} = $have;   # a real content update
  }
  my @missing;
  push @missing, 'brand suffix' unless $i->{title} =~ /\|\s*\Q$BRAND\E\s*$/;
  push @missing, 'CTA'          unless $h =~ /class="pseo-cta"/;
  push @missing, 'WhatsApp'     unless $h =~ m{wa\.me/};
  push @missing, 'Related'      unless $h =~ /data-pc="related"/;
  note("REPAIR $slug: " . join(', ', @missing) . ' (restored by fix-pseo-pages.pl)') if @missing;
}
# Registry entries for pages that no longer exist
for my $slug (sort keys %$reg) {
  next if defined $html{$slug} && !exists $fw->{$slug};
  delete $reg->{$slug};
}

# 4. index.json: real guides only, once each, in the tool's order
my (%seen, @out);
for my $e (@$idx) {
  my $s = $e->{slug} // '';
  next if $s eq '' || exists $fw->{$s} || !defined $html{$s} || $seen{$s}++;
  $e->{keyword} = $reg->{$s}{keyword} if $reg->{$s} && $reg->{$s}{keyword};
  push @out, $e;
}
for my $s (grep { exists $reg->{$_} && !$seen{$_} } sort keys %$reg) {
  my $i = page_info($html{$s});
  my $t = decode_entities(strip_tags($i->{h1} || $i->{title}));
  push @out, { slug => $s, path => "/$PSEO_DIR/$s.html", title => $t, keyword => $reg->{$s}{keyword},
               publishedAt => ($i->{datePublished} // '') };
  note("INDEX add $s");
}

save_forwards($fw);
spew($REGISTRY, json_encode($reg));
save_index(\@out);

my $n_real = grep { !exists $fw->{$_} } @slugs;
my $n_fw   = keys %$fw;
print "guard-pseo: $n_real guides, $n_fw forwards, " . scalar(@log) . " action(s)\n";
if (@log && $ENV{GITHUB_STEP_SUMMARY} && open my $s, '>>', $ENV{GITHUB_STEP_SUMMARY}) {
  print $s "### guard-pseo\n\n", map { "- $_\n" } @log;
  close $s;
}
