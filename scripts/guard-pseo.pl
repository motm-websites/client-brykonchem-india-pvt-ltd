#!/usr/bin/env perl
# Guards /pseo-pages/ against the publishing tool. Runs FIRST in the site
# pipeline, before fix-pseo-pages.pl.
#
# Site owner's decision (Dec 2026): NO merged or forwarding pages. Every guide
# stays live and indexable; this script never creates a forwarding page.
#
#  1. Forwards. pseo-pages/forwards.json must stay {}. Any entry in it, or any
#     page carrying the old <!-- pseo-forward --> marker, is reported with a
#     loud warning for a person to fix; nothing is changed automatically.
#  2. New pages. A page not yet in pseo-pages/registry.json is accepted and
#     recorded in the registry. Then:
#     - same primary keyword as an existing guide => the page stays live, gets
#       <!-- DUPLICATE-KEYWORD: <other slug> --> after <body>, and a loud
#       warning is printed (and written to the job summary) so someone can
#       give it a different topic;
#     - same topic in other words (its title or keyword shares 60% or more of
#       its meaningful words with an existing guide's title, H1 or keyword,
#       after dropping stop words and place names) => the page stays live,
#       gets <!-- DUPLICATE-TOPIC: <other slug> --> after <body> and a loud
#       warning;
#     - out of scope (a topic in ProcessClean.pm @OUT_OF_SCOPE) => loud
#       warning only;
#     - loud warnings (text never changed here) when the title is over 60
#       characters, the meta description is outside 140-155 characters or
#       the same as another guide's, or the topic matches none of the
#       brykonchem.com product families in Products.pm.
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
  load_index save_index page_info primary_keyword
  out_of_scope_topic is_forward ymd strip_tags decode_entities
);
use Products qw(topic_products);

my $REGISTRY = "$PSEO_DIR/registry.json";
our %STOP  = map { $_ => 1 } qw(a an the and or for in of to on at by with from into your our you how what which when why is are do does can vs versus guide guides best top processclean brykonchem);
our %PLACE = map { $_ => 1 } qw(pune mumbai maharashtra panvel ranjangaon hadapsar talegaon pimpri chinchwad kharadi chakan hinjewadi bhosari midc india indian thane nashik nagpur);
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


my @loud;
sub loud { my $m = shift; push @loud, $m; note("!!! WARNING: $m"); print "::warning title=guard-pseo::$m\n" if $ENV{GITHUB_ACTIONS} }

# 1. Forwards are not allowed any more: report, never create or restore.
loud("forwards.json lists $_ -> " . ($fw->{$_} || 'guides hub') . "; forwarding pages are not allowed, make it a real guide") for sort keys %$fw;
for my $slug (@slugs) {
  loud("$slug carries the pseo-forward marker; forwarding pages are not allowed, make it a real guide") if is_forward($html{$slug});
}

# 2. New pages
my @real = @slugs;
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
    loud("new guide $slug looks out of scope ($topic); it is live, check it");
  }
  my $kw = primary_keyword($idx_kw{$slug} || $i->{h1} || $i->{title});
  my ($dup) = grep { defined } map { $kw_owner{$_} } grep { $_ ne '' }
    $kw, primary_keyword($i->{h1}), primary_keyword($i->{title});
  if ($dup && $dup ne $slug) {
    # Never forward: keep the page live, mark it and shout.
    mark($slug, "<!-- DUPLICATE-KEYWORD: $dup -->");
    loud("new guide $slug has the same primary keyword as $dup ('$kw'); it is live and marked DUPLICATE-KEYWORD, give it a different topic");
  } elsif (my ($other, $pct, $what) = same_topic($slug, $i)) {
    # Same topic in other words: keep the page live, mark it and shout.
    mark($slug, "<!-- DUPLICATE-TOPIC: $other -->");
    loud("new guide $slug shares $pct% of its $what words with $other; it is live and marked DUPLICATE-TOPIC, give it a different topic");
  }
  # Checks on the page as the tool published it; the text is never changed here.
  my $title = decode_entities($i->{title});
  loud("new guide $slug: title is " . length($title) . " characters (max 60): $title") if length($title) > 60;
  my $desc = decode_entities($i->{desc});
  my $dl = length $desc;
  loud("new guide $slug: meta description is $dl characters (should be 140-155)") if $dl < 140 || $dl > 155;
  if ($desc ne '') {
    my ($same) = grep { $_ ne $slug && lc(decode_entities(page_info($html{$_})->{desc})) eq lc $desc } @real;
    loud("new guide $slug: meta description is the same as $same") if $same;
  }
  loud("new guide $slug: topic matches no product family on brykonchem.com (no products box; check the page)")
    unless topic_products(join ' ', $slug, $i->{title}, $i->{h1});
  $reg->{$slug} = { keyword => $kw, dateModified => ymd($i->{dateModified} || $i->{datePublished}) };
  $kw_owner{$kw} //= $slug;
  note("ACCEPT new guide $slug (keyword '$kw')");
}

# Marker comment right after <body>, once.
sub mark {
  my ($slug, $mark) = @_;
  if (index($html{$slug}, $mark) < 0 && $html{$slug} =~ s{(<body\b[^>]*>)}{$1\n$mark}i) {
    spew("$PSEO_DIR/$slug.html", $html{$slug});
  }
}

# Topic check for a new guide: its title or its keyword shares 60% or more of
# its meaningful words with the title, H1 or keyword of an existing guide.
# Meaningful words: lower case, no stop words or place names, plural "s"
# dropped; supplier/manufacturer/dealer/distributor count as one word.
sub topic_words {
  my $t = lc decode_entities(strip_tags(shift // ''));
  $t =~ s/\s*\|\s*\Q$BRAND\E.*$//i;
  my %w;
  for my $x (split /[^a-z0-9]+/, $t) {
    next if $x eq '' || $STOP{$x} || $PLACE{$x};
    $x =~ s/(?<=[a-z]{3})s$// unless $x =~ /ss$/;
    $x = 'supplier' if $x =~ /^(?:supplier|manufacturer|dealer|distributor)$/;
    $w{$x} = 1;
  }
  return \%w;
}
sub same_topic {
  my ($slug, $i) = @_;
  my %mine = (title => topic_words($i->{title}), keyword => topic_words($idx_kw{$slug} || $i->{h1}));
  my ($best, $best_pct, $best_what) = ('', 0, '');
  for my $other (grep { exists $reg->{$_} && $_ ne $slug } @real) {
    my $o = page_info($html{$other});
    my @theirs = map { topic_words($_) } $o->{title}, $o->{h1}, $reg->{$other}{keyword} // '';
    for my $what (qw(title keyword)) {
      my @w = keys %{ $mine{$what} };
      next if @w < 2;
      for my $t (@theirs) {
        my $pct = int(100 * (grep { $t->{$_} } @w) / @w);
        ($best, $best_pct, $best_what) = ($other, $pct, $what) if $pct > $best_pct;
      }
    }
  }
  return $best_pct >= 60 ? ($best, $best_pct, $best_what) : ();
}

# 3. Re-published guides
for my $slug (grep { exists $reg->{$_} } @slugs) {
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
  next if defined $html{$slug};
  delete $reg->{$slug};
}

# 4. index.json: real guides only, once each, in the tool's order
my (%seen, @out);
for my $e (@$idx) {
  my $s = $e->{slug} // '';
  next if $s eq '' || !defined $html{$s} || $seen{$s}++;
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

spew($REGISTRY, json_encode($reg));
save_index(\@out);

my $n_real = @slugs;
my $n_fw   = keys %$fw;
print "guard-pseo: $n_real guides, $n_fw forwards, " . scalar(@log) . " action(s)\n";
if (@loud) {
  print "\n", "!" x 72, "\n", "guard-pseo: " . scalar(@loud) . " WARNING(S) NEED A PERSON:\n", map({ "  - $_\n" } @loud), "!" x 72, "\n";
}
if (@log && $ENV{GITHUB_STEP_SUMMARY} && open my $s, '>>', $ENV{GITHUB_STEP_SUMMARY}) {
  print $s "### guard-pseo\n\n", (@loud ? ("**" . scalar(@loud) . " warning(s) need a person:**\n\n", map({ "- :warning: $_\n" } @loud), "\n") : ()), map { "- $_\n" } @log;
  close $s;
}
