#!/usr/bin/env perl
# Applies the site's SEO and template fixes to every page in pseo-pages/, so
# pages the PSEO tool publishes (or republishes) later get them too. Idempotent:
# a page that already has every fix is left byte-for-byte unchanged, so it is
# safe to run on every push. Run from the repo root:  perl scripts/fix-pseo-pages.pl
#
# Per page it:
#   - shortens the known over-long <title>s (only while the old title is present)
#   - restores the shared site header/footer when a page was published without them
#   - swaps the oversized 5000px logo for the 400px PNG the homepage uses
#   - lazy-loads the footer logo
#   - fixes the "Applicationsg" footer typo
#   - adds a visible "Home > page" breadcrumb above the H1
#   - (re)generates one marked <head> block with Open Graph + Twitter tags,
#     BreadcrumbList JSON-LD and the breadcrumb CSS, built from the page's own
#     title, meta description, canonical URL and first article image
#   - keeps 1 internal article link per anchor text, turning later repeats
#     into plain text (same words, no link)
#   - renames the generic "Learn more" CTA button to "Request a Process Assessment"
# It never touches canonical URLs, analytics, forms or article wording.
use strict;
use warnings;

my $SITE      = 'https://brykonchem.in';
my $DIR       = 'pseo-pages';
my $DEF_IMG   = "$SITE/assets/hero-process-chemistry.jpg";
my @DEF_DIMS  = (1376, 768);
my $DEF_ALT   = 'Industrial process plant with stainless steel tanks and process pipework';
my $BLOCK_RE  = qr{[ \t]*<!-- pseo-fix:start .*?<!-- pseo-fix:end -->[ \t]*\r?\n?}s;

# slug => [current long title, shorter title]. Applied only while the page still
# has the long title, so a later title change made in the PSEO tool wins.
my %TITLES = (
  'alkaline-cleaning-in-dairy-plants-for-fat-and-protein-residues' => [
    'How Should Dairy Plants Use Alkaline Cleaning for Fat and Protein Residues?',
    'Alkaline Cleaning for Fat and Protein Residues in Dairy Plants'],
  'boiler-corrosion-control-in-pimpri-chinchwad' => [
    'How Can Facilities Manage Boiler Corrosion Control in Pimpri-Chinchwad?',
    'Boiler Corrosion Control in Pimpri-Chinchwad | Brykonchem'],
  'canteen-cleaning-chemicals-in-kharadi-it-park-canteens' => [
    'Which Canteen Cleaning Chemicals Suit IT Park Canteens in Kharadi?',
    'Canteen Cleaning Chemicals for Kharadi IT Park Canteens'],
  'choosing-the-right-cleaning-chemicals-for-your-food-processing-facility' => [
    'How Do You Choose the Right Cleaning Chemicals for Your Food Processing Facility?',
    'Choosing Cleaning Chemicals for Your Food Processing Facility'],
  'cleaning-chemical-distributor-in-pune' => [
    'Cleaning Chemical Distributor in Pune for Process and Facility Hygiene',
    'Cleaning Chemical Distributor in Pune for Process Hygiene'],
  'cleaning-chemicals-distributor-in-maharashtra' => [
    'Cleaning Chemicals Distributor in Maharashtra for Process Hygiene and Water Treatment',
    'Cleaning Chemicals Distributor in Maharashtra | Brykonchem'],
  'cooling-tower-water-treatment' => [
    'How Does Cooling Tower Water Treatment Control Scale, Corrosion and Microbial Risk?',
    'Cooling Tower Water Treatment: Scale, Corrosion &amp; Microbes'],
  'cooling-water-treatment-for-industrial-cooling-towers' => [
    'How Does Cooling Water Treatment for Industrial Cooling Towers Control Scale and Corrosion?',
    'Cooling Water Treatment for Industrial Cooling Towers'],
  'hand-hygiene-in-food-plants-wash-stations-and-routine' => [
    'How Should Food Plants Set Up Hand Hygiene Wash Stations and Routines?',
    'Hand Hygiene in Food Plants: Wash Stations and Routines'],
);

opendir my $dh, $DIR or die "Cannot open $DIR: $!";
my @files = map { "$DIR/$_" } sort grep { /\.html?$/i } readdir $dh;
closedir $dh;

my %src = map { $_ => slurp($_) } @files;

# Shared header/footer, taken from a page that has both (the PSEO tool copies
# them from the homepage). Links are made root-absolute so they work on pages
# without a <base href>.
my ($HEADER, $FOOTER);
for my $f (@files) {
  my $h = $src{$f};
  next unless $h =~ m{(<nav id="nav">.*?</nav>)\s*<main}s;
  my $nav = $1;
  next unless $h =~ m{(<footer id="footer">.*?</footer>)}s;
  ($HEADER, $FOOTER) = ($nav, $1);
  for ($HEADER, $FOOTER) {
    s{\b(src|href)="assets/}{$1="/assets/}g;
    s{\bhref="#}{href="/#}g;
  }
  last;
}

my $changed = 0;
for my $file (@files) {
  my $html = $src{$file};
  my $orig = $html;
  my $eol  = $html =~ /\r\n/ ? "\r\n" : "\n";

  unless ($html =~ m{<head\b[^>]*>.*?</head>}is && $html =~ m{<main\b}i) {
    warn "SKIP (no <head> or <main>): $file\n";
    next;
  }
  (my $slug = $file) =~ s{^.*/|\.html?$}{}g;

  # 1. Shorter title
  if (my $t = $TITLES{$slug}) {
    $html =~ s{<title>\Q$t->[0]\E</title>}{<title>$t->[1]</title>};
  }

  # 2. Restore header/footer on pages published without them
  my $restored = 0;
  if ($HEADER && $html !~ /<nav id="nav"/) {
    $html =~ s{(<body\b[^>]*>)}{$1$eol$HEADER}i and $restored = 1;
  }
  if ($FOOTER && $html !~ /<footer id="footer"/) {
    $html =~ s{(</body>)}{$FOOTER$eol$1}i;
  }

  # 3. Oversized logo -> the 400px PNG (same artwork and aspect ratio)
  $html =~ s{(src="/?assets/)Brykonchem_Logo_\.webp"}{$1Brykonchem_Logo_400w.png"}g;

  # 4. Lazy-load the footer logo
  $html =~ s{(<a id="footer-logo"[^>]*>\s*<img)(?![^>]*\bloading=)}{$1 loading="lazy" decoding="async"}g;

  # 5. Footer typo
  $html =~ s{Industrial Applicationsg</p>}{Industrial Applications</p>}g;

  # 6. Visible breadcrumb. Everything below searches after <body> only: the
  # generated <head> CSS has comments that mention "<main>".
  my ($h1) = $html =~ m{<body\b.*?<h1\b[^>]*>(.*?)</h1>}is;
  $h1 = defined $h1 ? trim(strip_tags($h1)) : '';
  if ($h1 ne '' && $html !~ /class="pseo-breadcrumb"/) {
    my $crumb = qq{<nav class="pseo-breadcrumb" aria-label="Breadcrumb"><ol>}
              . qq{<li><a href="/">Home</a></li>}
              . qq{<li aria-current="page">$h1</li></ol></nav>};
    $html =~ s{(<body\b.*?<main\b[^>]*>)}{$1$eol  $crumb}is;
  }

  # 7. Repeated anchor text ("Some anchor texts are used more than once"):
  # inside <main> only, so nav, footer and head JSON-LD are untouched.
  $html =~ s{(<body\b.*?)(<main\b.*?</main>)}{$1 . dedupe_links($2)}ise;

  # 7b. Generic "Learn more" CTA button -> descriptive anchor text
  $html =~ s{(<a\b[^>]*\bclass="pseo-cta-button"[^>]*>)\s*Learn more\s*(</a>)}{$1Request a Process Assessment$2}gi;

  # 8. Generated <head> block (rebuilt every run so it tracks the page)
  $html =~ s{$BLOCK_RE}{};
  my $block = head_block($html, $h1, $restored || $html =~ /<nav id="nav"/);
  $html =~ s{(</head>)}{$block$1}i;

  next if $html eq $orig;
  spew($file, $html);
  print "Fixed $file\n";
  $changed++;
}
print "$changed file(s) updated.\n";

sub head_block {
  my ($html, $h1, $has_header) = @_;
  my ($head) = $html =~ m{<head\b[^>]*>(.*?)</head>}is;
  my $eol = $html =~ /\r\n/ ? "\r\n" : "\n";

  my ($title) = $head =~ m{<title>(.*?)</title>}is;
  my ($desc)  = $head =~ m{<meta\s+name="description"\s+content="([^"]*)"}i;
  my ($canon) = $head =~ m{<link\s+rel="canonical"\s+href="([^"]+)"}i;
  $_ = defined $_ ? trim($_) : '' for $title, $desc, $canon;

  # First article image inside <main>, otherwise the homepage hero.
  my ($main) = $html =~ m{<body\b.*?(<main\b.*?</main>)}is;
  $main //= '';
  my ($img_tag) = $main =~ m{(<img\b[^>]*\bsrc="https://[^"]+"[^>]*>)}i;
  my ($img, $alt, @dims);
  if ($img_tag) {
    ($img) = $img_tag =~ m{\bsrc="([^"]+)"};
    ($alt) = $img_tag =~ m{\balt="([^"]*)"};
    @dims  = ($img_tag =~ m{\bwidth="(\d+)"} ? $1 : (), $img_tag =~ m{\bheight="(\d+)"} ? $1 : ());
    @dims  = () unless @dims == 2;
  } else {
    ($img, $alt, @dims) = ($DEF_IMG, $DEF_ALT, @DEF_DIMS);
  }
  $alt = $title if !defined $alt || $alt eq '';

  my @l = ('<!-- pseo-fix:start (generated by scripts/fix-pseo-pages.pl; do not edit) -->');
  # Respect any Open Graph tags the PSEO tool adds itself in future.
  if ($head !~ /property="og:/i) {
    push @l,
      qq{<meta property="og:type" content="article" />},
      qq{<meta property="og:site_name" content="Brykonchem" />},
      qq{<meta property="og:locale" content="en_IN" />},
      qq{<meta property="og:title" content="} . attr($title) . qq{" />},
      qq{<meta property="og:description" content="$desc" />},
      qq{<meta property="og:url" content="$canon" />},
      qq{<meta property="og:image" content="$img" />};
    push @l, qq{<meta property="og:image:width" content="$dims[0]" />},
             qq{<meta property="og:image:height" content="$dims[1]" />} if @dims;
    push @l, qq{<meta property="og:image:alt" content="} . attr($alt) . qq{" />};
  }
  if ($head !~ /name="twitter:/i) {
    push @l,
      qq{<meta name="twitter:card" content="summary_large_image" />},
      qq{<meta name="twitter:title" content="} . attr($title) . qq{" />},
      qq{<meta name="twitter:description" content="$desc" />},
      qq{<meta name="twitter:image" content="$img" />};
  }
  if ($h1 ne '' && $canon ne '') {
    push @l, '<script type="application/ld+json">' . json_obj(
      '@context' => 'https://schema.org',
      '@type'    => 'BreadcrumbList',
      'itemListElement' => [
        { '@type' => 'ListItem', 'position' => 1, 'name' => 'Home', 'item' => "$SITE/" },
        { '@type' => 'ListItem', 'position' => 2, 'name' => decode($h1), 'item' => $canon },
      ]) . '</script>';
  }
  my $css = 'main nav.pseo-breadcrumb{margin:0 0 1.25rem;font-size:.875rem;line-height:1.5;color:#4a5568}'
          . 'main nav.pseo-breadcrumb ol{list-style:none;margin:0;padding:0;display:flex;flex-wrap:wrap;gap:.25rem .5rem}'
          . 'main nav.pseo-breadcrumb li{margin:0;padding:0;color:inherit}'
          . 'main nav.pseo-breadcrumb li+li::before{content:"\203A";margin-right:.5rem;color:#718096}';
  # Pages on the older template had no fixed header, so they need the same top
  # clearance the other PSEO pages use or the header would cover the H1.
  $css .= '.pseo-page{padding-top:7rem}' if $has_header && $html =~ /<main class="pseo-page"/;
  push @l, "<style>$css</style>", '<!-- pseo-fix:end -->';
  return join($eol, @l) . $eol;
}

# Keeps the first internal link per anchor text; later repeats become their
# inner HTML (same words and formatting, no link). Styled links (class="...",
# e.g. CTA buttons), same-page #links and external links are left alone.
sub dedupe_links {
  my $main = shift;
  my %seen;
  $main =~ s{(<a\b([^>]*)>(.*?)</a>)}{
    my ($a, $attrs, $inner) = ($1, $2, $3);
    my ($href) = $attrs =~ m{\bhref="([^"]*)"};
    my $text = trim(strip_tags($inner));
    defined $href && is_internal($href) && $attrs !~ /\bclass=/ && $text ne ''
      && $seen{$text}++ ? $inner : $a
  }gise;
  return $main;
}
sub is_internal {
  my $h = shift;
  return $h =~ m{^(https?:)?//(www\.)?brykonchem\.in(/|$)}i
      || $h !~ m{^(\#|//|[a-z][a-z0-9+.-]*:)}i;
}

sub json_obj {
  my @kv = @_;
  my @out;
  while (my ($k, $v) = splice @kv, 0, 2) { push @out, json_str($k) . ':' . json_val($v) }
  return '{' . join(',', @out) . '}';
}
sub json_val {
  my $v = shift;
  return '[' . join(',', map { json_val($_) } @$v) . ']' if ref $v eq 'ARRAY';
  return json_obj(map { ($_ => $v->{$_}) } sort_keys($v)) if ref $v eq 'HASH';
  return $v if $v =~ /^\d+$/;
  return json_str($v);
}
sub sort_keys { my $h = shift; my %o = ('@type' => 0, position => 1, name => 2, item => 3); sort { ($o{$a} // 9) <=> ($o{$b} // 9) } keys %$h }
sub json_str {
  my $s = shift;
  $s =~ s/(["\\])/\\$1/g;
  $s =~ s/</\\u003c/g;
  $s =~ s/([\x00-\x1f])/sprintf '\\u%04x', ord $1/ge;
  return qq{"$s"};
}
sub strip_tags { my $s = shift; $s =~ s/<[^>]*>//g; $s =~ s/\s+/ /g; $s }
sub trim       { my $s = shift; $s =~ s/^\s+|\s+$//g; $s }
sub decode {
  my $s = shift;
  $s =~ s/&quot;/"/g; $s =~ s/&#0?39;|&apos;/'/g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&amp;/&/g;
  return $s;
}
# Title text is already HTML-escaped; only quotes need escaping inside attributes.
sub attr { my $s = shift; $s =~ s/"/&quot;/g; $s }
sub slurp { my $f = shift; open my $in, '<:raw', $f or die "Cannot read $f: $!"; local $/; my $c = <$in>; close $in; $c }
sub spew  { my ($f, $c) = @_; open my $out, '>:raw', $f or die "Cannot write $f: $!"; print $out $c; close $out }
