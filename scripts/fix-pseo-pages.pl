#!/usr/bin/env perl
# Applies the site's SEO and template fixes to every real page in pseo-pages/,
# so pages the pSEO tool publishes (or re-publishes) later get them too.
# Idempotent: a page that already has every fix is left byte-for-byte
# unchanged. Forwarding pages (<!-- pseo-forward -->) and the guides hub
# (pseo-pages/index.html) are skipped. Run from the repo root:
#   perl scripts/fix-pseo-pages.pl [--only=feature,feature] [--check]
# --check makes no changes and exits 1 when a page would change.
#
# Features (all on by default):
#   chrome   restore the shared header/footer on pages published without them;
#            400px logo; footer typo
#   brand    "<title> | ProcessClean" (max 60 chars), og:site_name, legal name
#            "Brykonchem India Pvt. Ltd.", Article JSON-LD author/publisher,
#            H1 casing (CIP, pH, vs, Pimpri-Chinchwad), pixel debug:false
#   crumbs   visible "Home > Guides > page" breadcrumb + BreadcrumbList JSON-LD
#   updated  visible "Updated: <date>" under the H1 (dateModified, else
#            datePublished); dateModified added when missing (= datePublished)
#   links    links to forwarding pages point to the page that replaced them;
#            links to missing pages are unlinked; one link per anchor text
#   corp     first mention of up to 3 topics links to the matching
#            brykonchem.com product page (only when the page has none yet)
#   cta      one CTA block with "Request a Process Assessment", WhatsApp and
#            call buttons; the sidebar CTA is removed
#   related  a "Related guides" block with 4 links to the most related pages
#   toc      "On this page" list rebuilt from the section headings
#   faq      FAQPage JSON-LD rebuilt from the visible FAQ
#   products "Related ProcessClean products" box before the Conclusion, from
#            scripts/lib/Products.pm (names and uses as on brykonchem.com);
#            skipped where the products are woven into the text
#   perf     shared CSS moved to /assets/css/pseo.css when it is the known
#            pSEO stylesheet (else comments/whitespace stripped), font
#            preconnects, favicon type, lazy-loaded images below the first
# dateModified is never changed for any of these (they are not content edits).
use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Digest::MD5 qw(md5_hex);
use Encode qw(encode);
use ProcessClean qw(
  $SITE $BRAND $BRAND_LONG $LEGAL $ORG_ID $TEL $TEL_DISP $WA_NUM $PSEO_DIR $HUB_PATH $HUB_URL
  slurp spew json_decode load_forwards load_index page_info brand_title strip_tags
  decode_entities encode_attr html_escape url_encode trim human_date ymd is_forward
);
use Products qw(%GROUP %PRODUCT @BRANDS products_for);

my %ALL = map { $_ => 1 } qw(chrome brand crumbs updated links corp cta related toc faq products perf);
my %on  = %ALL;
my $check = 0;
for (@ARGV) {
  if (/^--only=(.+)$/) { %on = map { $_ => 1 } split /,/, $1; die "Unknown feature in $1\n" if grep { !$ALL{$_} } keys %on }
  elsif ($_ eq '--check') { $check = 1 }
  else { die "Unknown option $_\n" }
}

my $CSS_HREF = '/assets/css/pseo.css';
# Normalised (comments and all whitespace removed) MD5s of the inline <head>
# CSS the pSEO tool's "prose" template ships. Pages carrying exactly one of
# these get the shared stylesheet instead; anything else stays inline.
my %KNOWN_CSS = map { $_ => 1 } qw(
  b21d234af06596c9715ff7d636ee46f8
  1480d31e6f800086850b846974aadc3f
);
my $BLOCK_RE = qr{[ \t]*<!-- pseo-fix:start .*?<!-- pseo-fix:end -->[ \t]*\r?\n?}s;
my $CONCL_RE = qr{<section class="pseo-section">\s*<h2[^>]*>\s*Conclusion\s*</h2>};

# CSS for the blocks this script adds (breadcrumb, Updated line, CTA buttons,
# Related guides, products box). Kept in /assets/css/pseo.css between the
# pc-components markers (rewritten here when it changes).
my $COMPONENT_CSS = join '',
  'main nav.pseo-breadcrumb{margin:0 0 .75rem;font-size:.875rem;line-height:1.5;color:#4a5568;min-width:0}',
  'main nav.pseo-breadcrumb ol{list-style:none;margin:0;padding:0;display:flex;flex-wrap:nowrap;align-items:baseline;gap:.5rem;white-space:nowrap;overflow:hidden;min-width:0}',
  'main nav.pseo-breadcrumb li{list-style:none;margin:0;padding:0;color:inherit;flex:none}',
  'main nav.pseo-breadcrumb li::marker{content:none}',
  'main nav.pseo-breadcrumb li+li::before{content:"\203A";margin-right:.5rem;color:#718096}',
  'main nav.pseo-breadcrumb li[aria-current]{flex:0 1 auto;min-width:0;overflow:hidden;text-overflow:ellipsis}',
  'main nav.pseo-breadcrumb a{color:#011f55;text-decoration:none}main nav.pseo-breadcrumb a:hover{text-decoration:underline}',
  '@media (min-width:861px){main .pseo-main{padding-right:clamp(0px,calc(1352px - 100vw),3.5rem)}}',
  'main .pc-updated{margin:.25rem 0 0;font-size:.9rem;color:#4a5568}',
  'main .pc-cta-actions{display:flex;flex-wrap:wrap;justify-content:center;align-items:center;gap:.75rem;margin-top:1rem}',
  'main .pc-cta-actions a{margin-top:0 !important}',
  'main .pc-cta-actions a.pc-btn{display:inline-flex;align-items:center;justify-content:center;min-height:44px;padding:.7rem 1.4rem;border-radius:999px;font-weight:600;text-decoration:none !important}',
  'main .pc-cta-actions a.pc-btn--wa{background:#1a9e52;color:#fff !important}',
  'main .pc-cta-actions a.pc-btn--call{background:#fff;color:#011f55 !important;border:2px solid #011f55}',
  'main .pseo-related-pages ul{margin:0;padding-left:1.25rem}main .pseo-related-pages li{margin:0 0 .5rem;line-height:1.5}',
  'main aside.pc-products{margin:2.5rem 0;padding:1.25rem 1.4rem;border:1px solid #e2e8f0;border-left:4px solid #011f55;border-radius:10px;background:#f8fafc}',
  'main aside.pc-products p.pc-products__title{margin:0 0 .6rem;font-family:Manrope,system-ui,sans-serif;font-weight:700;font-size:1.1rem;color:#011f55}',
  'main aside.pc-products ul{margin:0 0 .75rem;padding-left:1.25rem}main aside.pc-products li{margin:0 0 .35rem;line-height:1.55}',
  'main aside.pc-products p.pc-products__more{margin:0;font-size:.95rem;color:#4a5568}';

# brykonchem.com product pages, linked from the first mention of each topic.
my @CORP = (
  [membrane  => qr/\b(?:RO |reverse osmosis )?membrane cleaning\b/i, 'https://brykonchem.com/membrane-performance-solutions/'],
  [cip       => qr/\bCIP(?: chemicals?| chemistry| cleaning)?\b/,    'https://brykonchem.com/cip-chemicals/'],
  [alkaline  => qr/\balkaline (?:cleaning|cleaners?|detergents?)\b/i, 'https://brykonchem.com/cip-chemicals/alkaline-cleaning/'],
  [acid      => qr/\bacid (?:cleaning|cleaners?)\b|\bdescaling\b/i,   'https://brykonchem.com/cip-chemicals/acid-cleaning-descaling/'],
  [foam      => qr/\bfoam cleaning\b|\bopen[- ]plant cleaning\b/i,    'https://brykonchem.com/cip-chemicals/foam-open-plant-cleaning/'],
  [heavy     => qr/\bheavy[- ]duty cleaning\b/i,                      'https://brykonchem.com/cip-chemicals/heavy-duty-specialized-cleaning/'],
  [surface   => qr/\b(?:surface|multi-?purpose) cleaning\b/i,         'https://brykonchem.com/cip-chemicals/general-surface-multipurpose-cleaning/'],
  [sanitise  => qr/\bsanitization\b|\bsanitisation\b|\bdisinfection\b/i, 'https://brykonchem.com/cip-chemicals/sanitization-disinfection/'],
  [hygiene   => qr/\bhygiene (?:and|&amp;) sanitation\b|\bhand hygiene\b/i, 'https://brykonchem.com/hygiene-sanitation-solutions/'],
  [boiler    => qr/\bboiler (?:water )?treatment\b|\boxygen scavengers?\b/i, 'https://brykonchem.com/boiler-water-treatment-solutions/'],
  [cooling   => qr/\bcooling (?:tower |water )?treatment\b|\bbiodispersants?\b/i, 'https://brykonchem.com/cooling-water-performance-solutions/'],
  [effluent  => qr/\beffluent treatment\b|\bwastewater treatment\b|\bcoagulants?\b/i, 'https://brykonchem.com/effluent-wastewater-treatment-solutions/'],
  [antiscal  => qr/\bantiscalants?\b/i, 'https://brykonchem.com/ro-membrane-treatment-care-solutions/'],
  [conveyor  => qr/\bconveyor lubricants?\b|\bconveyor lubrication\b/i, 'https://brykonchem.com/cip-chemicals/hygiene-process-support/'],
);
my $RO_CORP = 'https://brykonchem.com/ro-membrane-treatment-care-solutions/';

# ------------------------------------------------------------------ load
opendir my $dh, $PSEO_DIR or die "Cannot open $PSEO_DIR: $!";
my @files = map { "$PSEO_DIR/$_" } sort grep { /\.html?$/i && $_ ne 'index.html' } readdir $dh;
closedir $dh;
my %src  = map { $_ => slurp($_) } @files;
my $fw   = load_forwards();
my %exists = map { m{([^/]+)\.html$}; ($1 => 1) } @files;
my %info;     # slug => page_info of real pages
for my $f (@files) {
  my ($s) = $f =~ m{([^/]+)\.html?$};
  next if exists $fw->{$s} || is_forward($src{$f});
  $info{$s} = page_info($src{$f});
}

# Shared header/footer, taken from a page that has both, for pages published
# without them (the deploy stamps the current partials over these anyway).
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

my %related = $on{related} ? related_map() : ();

my ($changed, @would) = (0);
for my $file (@files) {
  my ($slug) = $file =~ m{([^/]+)\.html?$};
  next unless $info{$slug};
  my $html = $src{$file};
  my $orig = $html;
  my $eol  = "\n";
  unless ($html =~ m{<head\b[^>]*>.*?</head>}is && $html =~ m{<main\b}i) {
    warn "SKIP (no <head> or <main>): $file\n";
    next;
  }

  chrome(\$html)            if $on{chrome};
  brand(\$html, $slug)      if $on{brand};
  links(\$html, $slug)      if $on{links};
  crumbs(\$html, $slug)     if $on{crumbs};
  updated(\$html)           if $on{updated};
  cta(\$html, $slug)        if $on{cta};
  corp(\$html, $slug)       if $on{corp};
  toc(\$html, $slug)        if $on{toc};
  related(\$html, $slug)    if $on{related};
  faq_schema(\$html)        if $on{faq};
  products(\$html, $slug)   if $on{products};
  perf(\$html)              if $on{perf};
  head_block(\$html, $slug) if $on{crumbs} || $on{brand} || $on{cta} || $on{related} || $on{updated};

  next if $html eq $orig;
  if ($check) { push @would, $file; next }
  spew($file, $html);
  print "Fixed $file\n";
  $changed++;
}
# Keep the component CSS in the shared stylesheet in step with this script.
{
  my $cssf = ".$CSS_HREF";
  if (-f $cssf) {
    my $c = slurp($cssf);
    my $blk = "/* pc-components:start (generated by scripts/fix-pseo-pages.pl; do not edit) */\n$COMPONENT_CSS\n/* pc-components:end */\n";
    my $new = $c =~ m{/\* pc-components:start.*?pc-components:end \*/\n}s ? $c =~ s{/\* pc-components:start.*?pc-components:end \*/\n}{$blk}sr : $c . $blk;
    if ($new ne $c) { if ($check) { push @would, $cssf } else { spew($cssf, $new); print "Updated $cssf\n" } }
  }
}
if ($check) {
  print @would ? "Would change:\n" . join('', map { "  $_\n" } @would) : "No changes needed.\n";
  exit(@would ? 1 : 0);
}
print "$changed file(s) updated.\n";

# ================================================================ features
sub main_ref { my $h = shift; return $$h =~ m{(<main\b.*?</main>)}s ? $1 : '' }
sub edit_main {
  my ($h, $code) = @_;
  $$h =~ s{(<body\b.*?)(<main\b.*?</main>)}{ my ($a, $m) = ($1, $2); local $_ = $m; $code->(); $a . $_ }se;
}

sub chrome {
  my $h = shift;
  if ($HEADER && $$h !~ /<nav id="nav"/) { $$h =~ s{(<body\b[^>]*>)}{$1\n$HEADER}i }
  if ($FOOTER && $$h !~ /<footer id="footer"/) { $$h =~ s{(</body>)}{$FOOTER\n$1}i }
  $$h =~ s{(src="/?assets/)Brykonchem_Logo_\.webp"}{$1Brykonchem_Logo_400w.png"}g;
  $$h =~ s{(<a id="footer-logo"[^>]*>\s*<img)(?![^>]*\bloading=)}{$1 loading="lazy" decoding="async"}g;
  $$h =~ s{Industrial Applicationsg</p>}{Industrial Applications</p>}g;
}

sub fix_h1_case {
  my $t = shift;
  $t =~ s/\bCip\b/CIP/g;
  $t =~ s/\bPh\b/pH/g;
  $t =~ s/\bVs\.?(?=\s)/vs/g;
  $t =~ s/\bPimpri-chinchwad\b/Pimpri-Chinchwad/gi;
  $t =~ s/\bRo\b/RO/g;
  return $t;
}

sub brand {
  my ($h, $slug) = @_;
  # Legal name, everywhere on the page (text and JSON-LD).
  $$h =~ s/\bBrykonchem\s+(?:India\s+)?Pvt\.?\s+Ltd\b\.?/$LEGAL/g;
  $$h =~ s/debug:true/debug:false/g;
  # H1 casing
  $$h =~ s{(<body\b.*?<h1\b[^>]*>)(.*?)(</h1>)}{$1 . fix_h1_case($2) . $3}se;
  # Title
  $$h =~ s{<title>(.*?)</title>}{'<title>' . brand_title(fix_h1_case($1)) . '</title>'}se;
  # Article JSON-LD: author/publisher = the site's organisation; headline and
  # description follow the page; dateModified present.
  $$h =~ s{(<script type="application/ld\+json">)(\s*\{(?:(?!</script>).)*?"\@type"\s*:\s*"Article"(?:(?!</script>).)*)(</script>)}{
    $1 . article_json($2, $h, $slug) . $3
  }se;
}

sub article_json {
  my ($json, $h, $slug) = @_;
  my $d = eval { json_decode($json) } or return $json;
  my $i = page_info($$h);
  my $org = { '@type' => 'Organization', '@id' => $ORG_ID, 'name' => $BRAND_LONG, 'url' => "$SITE/" };
  $d->{author}    = $org;
  $d->{publisher} = $org;
  $d->{headline}  = decode_entities($i->{h1}) if $i->{h1} ne '';
  $d->{description} = decode_entities($i->{desc}) if $i->{desc} ne '';
  $d->{mainEntityOfPage} = "$SITE/$PSEO_DIR/$slug.html";
  $d->{dateModified} //= $d->{datePublished} if $d->{datePublished};
  return ordered_json($d, [qw(@context @type headline description datePublished dateModified author publisher mainEntityOfPage)]);
}

# Compact JSON with the given keys first (stable output => idempotent runs).
sub ordered_json {
  my ($d, $order) = @_;
  my $enc = JSON::PP->new->canonical->allow_nonref;
  my %seen;
  my @k = grep { exists $d->{$_} && !$seen{$_}++ } (@$order, sort keys %$d);
  my $s = '{' . join(',', map { $enc->encode($_) . ':' . $enc->encode($d->{$_}) } @k) . '}';
  $s =~ s{</}{<\\/}g;
  return $s;
}

sub links {
  my ($h, $slug) = @_;
  edit_main($h, sub {
    s{<a\b([^>]*?)\bhref="(?:https?://(?:www\.)?brykonchem\.in)?/$PSEO_DIR/([^"#?]+?)\.html([^"]*)"([^>]*)>(.*?)</a>}{
      my ($pre, $target, $rest, $post, $inner) = ($1, $2, $3, $4, $5);
      if (exists $fw->{$target}) {
        my $keep = $fw->{$target};
        if ($keep eq $slug) { $inner }
        elsif ($keep eq '') { qq{<a${pre}href="$HUB_PATH"$post>$inner</a>} }
        else { qq{<a${pre}href="/$PSEO_DIR/$keep.html"$post>$inner</a>} }
      }
      elsif (!$exists{$target}) { warn "Unlinked missing page $target in $slug\n"; $inner }
      else { qq{<a${pre}href="/$PSEO_DIR/$target.html$rest"$post>$inner</a>} }
    }gse;
    $_ = dedupe_links($_);
  });
}

# Keeps the first internal link per anchor text inside article sections;
# later repeats become plain text. Styled links and the generated related/CTA
# blocks are left alone.
sub dedupe_links {
  my $m = shift;
  my %seen;
  my @keep;
  $m =~ s{(<section class="pseo-(?:related-pages|cta)".*?</section>|<nav\b.*?</nav>)}{push @keep, $1; "\x00K$#keep\x00"}gse;
  $m =~ s{(<a\b([^>]*)>(.*?)</a>)}{
    my ($a, $attrs, $inner) = ($1, $2, $3);
    my ($href) = $attrs =~ m{\bhref="([^"]*)"};
    my $text = lc trim(strip_tags($inner));
    (defined $href && $href !~ m{^(?:https?:)?//(?!(?:www\.)?brykonchem\.in)}i && $href !~ /^(?:#|mailto:|tel:)/
      && $attrs !~ /\bclass=/ && $text ne '' && $seen{$text}++) ? $inner : $a
  }gse;
  $m =~ s{\x00K(\d+)\x00}{$keep[$1]}g;
  return $m;
}

sub crumbs {
  my ($h, $slug) = @_;
  my $i = page_info($$h);
  my $name = html_escape(decode_entities($i->{h1}));
  my $crumb = qq{<nav class="pseo-breadcrumb" aria-label="Breadcrumb"><ol><li><a href="/">Home</a></li><li><a href="$HUB_PATH">Guides</a></li><li aria-current="page">$name</li></ol></nav>};
  edit_main($h, sub {
    s{<nav class="pseo-breadcrumb"[^>]*>.*?</nav>}{$crumb}s
      or s{(<main\b[^>]*>)}{$1\n  $crumb};
  });
}

sub updated {
  my $h = shift;
  # dateModified must exist; when missing it equals datePublished.
  if ($$h =~ /"datePublished"\s*:\s*"([^"]+)"/ && $$h !~ /"dateModified"\s*:/) {
    my $p = $1;
    $$h =~ s{("datePublished"\s*:\s*"[^"]+")}{$1,"dateModified":"$p"};
  }
  my $i = page_info($$h);
  my $d = ymd($i->{dateModified}) || ymd($i->{datePublished}) or return;
  my $line = qq{<p class="pc-updated">Updated: <time datetime="$d">} . human_date($d) . '</time></p>';
  edit_main($h, sub {
    s{<div class="pseo-meta">.*?</div>\s*}{}s;              # old template "Published ..." line
    s{\s*<p>\s*<strong>Author:</strong>.*?</p>}{}s;          # tool placeholders ("[publish date]")
    s{<p class="pc-updated">.*?</p>}{$line}s
      or s{(<h1\b[^>]*>.*?</h1>)}{$1\n    $line}s;
  });
}

sub cta {
  my ($h, $slug) = @_;
  my $i = page_info($$h);
  my $topic = decode_entities($i->{h1});
  my $wa = "https://wa.me/$WA_NUM?text=" . url_encode("Hi, I'm enquiring about $topic");
  edit_main($h, sub {
    s{\s*<div class="pseo-aside-cta">.*?</div>}{}s;
    my ($old) = m{(<section class="pseo-cta"[^>]*>.*?</section>)}s;
    my ($h2, $p) = ('Talk to the ProcessClean team',
      'Share your process, current chemistry and the cleaning problem you see. We will review it and recommend a cleaning chemistry and application approach for your conditions.');
    if ($old) {
      ($h2) = $old =~ m{<h2[^>]*>(.*?)</h2>}s if $old =~ m{<h2};
      ($p)  = $old =~ m{<p[^>]*>(.*?)</p>}s   if $old =~ m{<p\b};
    }
    my $block = join "\n",
      '<section class="pseo-cta" data-pc="cta">',
      "      <h2>$h2</h2>",
      "      <p>$p</p>",
      '      <div class="pc-cta-actions">',
      '        <a class="pseo-cta-button" href="/#contact-cta">Request a Process Assessment</a>',
      qq{        <a class="pc-btn pc-btn--wa" href="} . encode_attr($wa) . qq{" target="_blank" rel="noopener">WhatsApp us</a>},
      qq{        <a class="pc-btn pc-btn--call" href="tel:$TEL">Call $TEL_DISP</a>},
      '      </div>',
      '    </section>';
    s{<section class="pseo-cta"[^>]*>.*?</section>}{$block}s
      or s{(</div></div></div>\s*</main>)}{    $block$1}s;
  });
}

sub corp {
  my ($h, $slug) = @_;
  return if main_ref($h) =~ m{href="https://brykonchem\.com/};
  my $is_ro = $slug =~ /(?:^|-)ro-/ ? 1 : 0;
  edit_main($h, sub {
    # Only article paragraphs and list items, never headings, FAQ, CTA or links.
    my $body = $_;
    my $start = index($body, '<div class="pseo-main">');
    $start = 0 if $start < 0;
    my %first;
    for my $c (@CORP) {
      my ($key, $re) = @$c;
      pos($body) = undef;
      while ($body =~ m{(<(p|li)\b[^>]*>)(.*?)(</\2>)}gs) {
        my ($tagpos, $open_len, $inner) = ($-[0], length $1, $3);
        next if $tagpos < $start;
        my $before = substr($body, 0, $tagpos);
        next if $before =~ m{<section class="pseo-(?:faq|cta|related-pages|references)"[^>]*>(?:(?!</section>).)*$}s;
        my $plain = $inner;
        $plain =~ s{<a\b.*?</a>}{"\x01" x length $&}gse;   # mask existing links
        $plain =~ s{<[^>]*>}{"\x01" x length $&}gse;       # mask tags
        if ($plain =~ $re) { $first{$key} = [$tagpos + $open_len + $-[0], $+[0] - $-[0]]; last }
      }
      pos($body) = undef;
    }
    my @pick = (sort { $first{$a}[0] <=> $first{$b}[0] } keys %first)[0 .. 2];
    @pick = grep { defined } @pick;
    my %url = map { $_->[0] => $_->[2] } @CORP;
    $url{membrane} = $RO_CORP if $is_ro;
    for my $k (sort { $first{$b}[0] <=> $first{$a}[0] } @pick) {   # right to left keeps offsets valid
      my ($pos, $len) = @{ $first{$k} };
      my $text = substr($body, $pos, $len);
      substr($body, $pos, $len) = qq{<a href="$url{$k}">$text</a>};
    }
    $_ = $body;
  });
}

sub toc {
  my ($h, $slug) = @_;
  edit_main($h, sub {
    my %used;
    my @items;
    s{(<section class="pseo-section">\s*<h2)([^>]*)>(.*?)</h2>}{
      my ($open, $attrs, $text) = ($1, $2, $3);
      my $plain = trim(strip_tags($text));
      if ($plain =~ /^(?:conclusion|frequently asked questions|related (?:pages|guides))$/i) { "$open$attrs>$text</h2>" }
      else {
        my ($id) = $attrs =~ /\bid="([^"]+)"/;
        unless ($id) {
          ($id = lc decode_entities($plain)) =~ s/[^a-z0-9]+/-/g;
          $id =~ s/^-|-$//g;
          $attrs .= qq{ id="$id"};
        }
        $id .= '-' . $used{$id} if $used{$id}++;
        push @items, [$id, $plain];
        "$open$attrs>$text</h2>";
      }
    }gse;
    return unless @items;
    my $list = join '', map { qq{<li><a href="/$PSEO_DIR/$slug.html#$_->[0]">} . $_->[1] . '</a></li>' } @items;
    s{(<nav class="pseo-toc-nav"[^>]*>\s*<p class="pseo-toc-title">[^<]*</p>\s*<ol>).*?(</ol>)}{$1$list$2}s;
  });
}

# ---------------------------------------------------------------- related
my %TOPIC;
BEGIN {
  %TOPIC = (
    dairy => [qw(dairy milk)], beverage => [qw(beverage bottle brewery)], food => [qw(food)],
    hospitality => [qw(hotel housekeeping hospitality canteen)], membrane => [qw(ro membrane nf uf)],
    boiler => [qw(boiler)], cooling => [qw(cooling)], effluent => [qw(effluent wastewater etp coagulant flocculant)],
    water => [qw(water antiscalant)], cip => [qw(cip clean-in-place place)],
    sanitation => [qw(sanitizer sanitation disinfectant hygiene hand)], conveyor => [qw(conveyor belt belts lubricant)],
    floor => [qw(floor)], acid => [qw(acid descaling mineral passivation)], alkaline => [qw(alkaline alkalinity)],
    commercial => [qw(manufacturer manufacturers supplier suppliers dealer dealers distributor bulk)],
    industrial => [qw(industrial plants manufacturing degreasing)],
  );
}
my @PLACES = qw(pune mumbai maharashtra panvel ranjangaon hadapsar talegaon pimpri kharadi);

sub features_of {
  my $slug = shift;
  my %w = map { $_ => 1 } split /-/, $slug;
  my (%t, %p);
  for my $k (keys %TOPIC) { $t{$k} = 1 if grep { $w{$_} } @{ $TOPIC{$k} } }
  for my $pl (@PLACES) { $p{$pl} = 1 if $w{$pl} }
  return (\%t, \%p, \%w);
}

sub related_map {
  my @slugs = sort keys %info;
  my %f = map { my @x = features_of($_); ($_ => \@x) } @slugs;
  my %score;
  for my $x (@slugs) {
    for my $y (@slugs) {
      next if $x eq $y;
      my ($tx, $px) = @{ $f{$x} };
      my ($ty, $py) = @{ $f{$y} };
      my $s = 0;
      $s += ($_ eq 'commercial' || $_ eq 'industrial' ? 1 : 4) for grep { $ty->{$_} } keys %$tx;
      $s += 3 for grep { $py->{$_} } keys %$px;
      $score{$x}{$y} = $s;
    }
  }
  my %date = map { ($_ => ymd($info{$_}{datePublished})) } @slugs;
  my %pick;
  for my $x (@slugs) {
    my @cand = map { $_->[0] }
      sort { $b->[1] <=> $a->[1] || $date{$b->[0]} cmp $date{$a->[0]} || $a->[0] cmp $b->[0] }
      map { [$_, $score{$x}{$_}] } grep { $_ ne $x } @slugs;
    $pick{$x} = [ grep { defined } @cand[0 .. 3] ];
  }
  # Balance: every page should be linked from at least 3 related blocks. The
  # page whose block fits the under-linked page best, and whose weakest pick
  # has links to spare, gives up that slot.
  for my $round (1 .. 500) {
    my %in = map { ($_ => 0) } @slugs;
    $in{$_}++ for map { @$_ } values %pick;
    my ($low) = sort { $in{$a} <=> $in{$b} || $a cmp $b } grep { $in{$_} < 3 } @slugs;
    last unless $low;
    my (@hosts, %slot);
    for my $hst (@slugs) {
      next if $hst eq $low || grep { $_ eq $low } @{ $pick{$hst} };
      # weakest pick in this block that still has more than 3 inbound links
      my ($i) = sort { $score{$hst}{ $pick{$hst}[$a] } <=> $score{$hst}{ $pick{$hst}[$b] } || $b <=> $a }
                grep { $in{ $pick{$hst}[$_] } > 3 } 0 .. $#{ $pick{$hst} };
      next unless defined $i;
      $slot{$hst} = $i;
      push @hosts, $hst;
    }
    # Least relevance lost first: (fit of the under-linked page) minus (fit of
    # the pick it replaces); then the better fit; then name for stability.
    my %loss = map { ($_ => $score{$_}{$low} - $score{$_}{ $pick{$_}[ $slot{$_} ] }) } @hosts;
    @hosts = sort { $loss{$b} <=> $loss{$a} || $score{$b}{$low} <=> $score{$a}{$low} || $a cmp $b } @hosts;
    my $host = $hosts[0] or last;
    $pick{$host}[ $slot{$host} ] = $low;
    my $hs = $score{$host};
    @{ $pick{$host} } = sort { $hs->{$b} <=> $hs->{$a} || $a cmp $b } @{ $pick{$host} };
  }
  return %pick;
}

sub related {
  my ($h, $slug) = @_;
  my $picks = $related{$slug} or return;
  my $items = join "\n", map {
    my $t = html_escape(decode_entities(fix_h1_case($info{$_}{h1} || $_)));
    qq{        <li><a href="/$PSEO_DIR/$_.html">$t</a></li>}
  } grep { defined } @$picks;
  my $block = join "\n",
    '<section class="pseo-related-pages" data-pc="related">',
    '      <h2>Related guides</h2>',
    '      <ul>',
    $items,
    '      </ul>',
    '    </section>';
  edit_main($h, sub {
    s{<section class="pseo-related-pages"[^>]*>.*?</section>}{$block}s
      or s{(<section class="pseo-cta")}{$block\n    $1}s;
  });
}

# ---------------------------------------------------------------- schema
sub faq_schema {
  my $h = shift;
  my $m = main_ref($h);
  my @qa;
  while ($m =~ m{<details class="faq-item">\s*<summary>(.*?)</summary>\s*<div class="faq-answer">(.*?)</div>\s*</details>}gs) {
    my ($q, $a) = (trim(strip_tags($1)), trim(strip_tags($2)));
    push @qa, { '@type' => 'Question', 'name' => decode_entities($q),
                'acceptedAnswer' => { '@type' => 'Answer', 'text' => decode_entities($a) } };
  }
  my $json = @qa ? ordered_json({ '@context' => 'https://schema.org', '@type' => 'FAQPage', 'mainEntity' => \@qa },
                                [qw(@context @type mainEntity)]) : '';
  if ($$h =~ m{<script type="application/ld\+json">\s*\{[^<]*?"\@type"\s*:\s*"FAQPage"}) {
    $$h =~ s{<script type="application/ld\+json">\s*\{[^<]*?"\@type"\s*:\s*"FAQPage".*?</script>\n?}{ $json ? qq{<script type="application/ld+json">$json</script>\n} : '' }se;
  } elsif ($json) {
    $$h =~ s{(<script type="application/ld\+json">\s*\{[^<]*?"\@type"\s*:\s*"Article".*?</script>\n?)}{$1<script type="application/ld+json">$json</script>\n}s;
  }
}

# ---------------------------------------------------------------- products
# "Related ProcessClean products" box, placed before the Conclusion. Names
# and uses come from Products.pm only. The trade mark sign goes on the first
# mention of each brand word on the page. Pages whose text already names the
# products (<!-- pc-products:inline -->) get no box.
sub products {
  my ($h, $slug) = @_;
  my @names = products_for($slug);
  edit_main($h, sub {
    s{<aside class="pc-products"[^>]*>.*?</aside>\n    }{}s;
    return if !@names || /pc-products:inline/ || !/$CONCL_RE/;
    my $before = substr($_, 0, $-[0]);
    my (@li, @groups, %g);
    for my $n (@names) {
      my $p = $PRODUCT{$n} or die "Products.pm: unknown product '$n' for $slug\n";
      my ($grp, $use) = @$p;
      push @li, "<li><strong>$n</strong> &ndash; $use</li>";
      push @groups, $grp unless $g{$grp}++;
    }
    my $more = join ' &middot; ', map { qq{<a href="$GROUP{$_}[1]">$GROUP{$_}[0]</a>} } @groups;
    my $box = join "\n",
      '<aside class="pc-products" data-pc="products" aria-label="Related ProcessClean products">',
      '      <p class="pc-products__title">Related ProcessClean products</p>',
      '      <ul>', (map { "        $_" } @li), '      </ul>',
      qq{      <p class="pc-products__more">On brykonchem.com: $more. Ask our team which product and dose suit your process.</p>},
      '    </aside>';
    for my $b (@BRANDS) {
      next if $before =~ /\b\Q$b\E\x{2122}/;
      my $done = 0;
      $box =~ s{(>[^<]*)}{ my $t = $1; $t =~ s/\b(\Q$b\E)\b(?!\x{2122})/$1\x{2122}/ and $done = 1 unless $done; $t }ge;
    }
    s{($CONCL_RE)}{$box\n    $1};
  });
}

# ---------------------------------------------------------------- perf
sub minify_css {
  my $c = shift;
  $c =~ s{/\*.*?\*/}{}gs;
  $c =~ s/\s+/ /g;
  $c =~ s/\s*([{};])\s*/$1/g;
  $c =~ s/;}/}/g;
  return trim($c);
}
sub css_hash { my $c = shift; $c =~ s{/\*.*?\*/}{}gs; $c =~ s/\s+//g; md5_hex(encode('UTF-8', $c)) }

sub perf {
  my $h = shift;
  my ($head) = $$h =~ m{(<head\b[^>]*>.*?</head>)}s or return;
  my $new = $head;
  (my $nomanaged = $new) =~ s{$BLOCK_RE}{}g;
  my @styles = $nomanaged =~ m{<style[^>]*>(.*?)</style>}gs;
  my $prose = $$h =~ /class="pseo-generated-content/;
  if (@styles && $prose && $KNOWN_CSS{ css_hash(join '', @styles) }) {
    # Replace every inline <style> outside the managed block with one link.
    my $first = 1;
    my @parts = split /($BLOCK_RE)/, $new;
    for (@parts) {
      next if /^\s*<!-- pseo-fix:start/;
      s{[ \t]*<style[^>]*>.*?</style>[ \t]*\n?}{ $first-- > 0 ? qq{<link rel="stylesheet" href="$CSS_HREF" />\n} : '' }gse;
    }
    $new = join '', @parts;
  } else {
    my @parts = split /($BLOCK_RE)/, $new;
    for (@parts) {
      next if /^\s*<!-- pseo-fix:start/;
      s{(<style[^>]*>)(.*?)(</style>)}{$1 . minify_css($2) . $3}gse;
    }
    $new = join '', @parts;
  }
  # Fonts: preconnect + display=swap
  if ($new =~ m{fonts\.googleapis\.com/css}) {
    $new =~ s{(fonts\.googleapis\.com/css2?\?[^"]*)"}{ my $u = $1; $u =~ /display=/ ? qq{$u"} : qq{$u&amp;display=swap"} }ge;
    unless ($new =~ m{rel="preconnect" href="https://fonts\.googleapis\.com"}) {
      $new =~ s{(<link\b[^>]*href="https://fonts\.googleapis\.com/css)}{<link rel="preconnect" href="https://fonts.googleapis.com" />\n<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />\n$1};
    }
  }
  # Favicon with a type
  $new =~ s{<link rel="icon" href=}{<link rel="icon" type="image/png" href=}g;
  unless ($new =~ m{<link rel="icon"}) {
    $new =~ s{(<link rel="canonical"[^>]*>\n?)}{$1<link rel="icon" type="image/png" href="https://brykonchem.in/assets/brykonchem-siteicon-500x500.png" />\n};
  }
  $$h =~ s{\Q$head\E}{$new} if $new ne $head;
  # Lazy-load every article image except the first.
  edit_main($h, sub {
    my $n = 0;
    s{<img\b([^>]*)>}{
      my $a = $1;
      if ($n++ == 0) { $a =~ s/\s+loading="lazy"//; "<img$a>" }   # first image: load eagerly
      elsif ($a =~ /\bloading=/) { "<img$a>" }
      else { "<img loading=\"lazy\" decoding=\"async\"$a>" }
    }ge;
  });
}

# ---------------------------------------------------------------- head block
sub head_block {
  my ($h, $slug) = @_;
  $$h =~ s{$BLOCK_RE}{}g;
  # Open Graph / Twitter tags are generated here only.
  my ($head) = $$h =~ m{(<head\b[^>]*>.*?</head>)}s;
  (my $clean = $head) =~ s{[ \t]*<meta\s+(?:property="og:|name="twitter:)[^>]*>[ \t]*\n?}{}g;
  $$h =~ s{\Q$head\E}{$clean};
  my $i = page_info($$h);
  my ($title, $desc, $canon, $h1) = @$i{qw(title desc canonical h1)};
  my ($main) = $$h =~ m{(<main\b.*?</main>)}s;
  my ($img_tag) = ($main // '') =~ m{(<img\b[^>]*\bsrc="https://[^"]+"[^>]*>)}i;
  my ($img, $alt, @dims) = ("$SITE/assets/hero-process-chemistry.jpg",
    'Industrial process plant with stainless steel tanks and process pipework', 1376, 768);
  if ($img_tag) {
    ($img) = $img_tag =~ m{\bsrc="([^"]+)"};
    ($alt) = $img_tag =~ m{\balt="([^"]*)"};
    @dims = ($img_tag =~ m{\bwidth="(\d+)"} ? $1 : (), $img_tag =~ m{\bheight="(\d+)"} ? $1 : ());
    @dims = () unless @dims == 2;
  }
  $alt = $title if !defined $alt || $alt eq '';
  my @l = ('<!-- pseo-fix:start (generated by scripts/fix-pseo-pages.pl; do not edit) -->');
  push @l,
    qq{<meta property="og:type" content="article" />},
    qq{<meta property="og:site_name" content="$BRAND_LONG" />},
    qq{<meta property="og:locale" content="en_IN" />},
    qq{<meta property="og:title" content="} . encode_attr($title) . qq{" />},
    qq{<meta property="og:description" content="$desc" />},
    qq{<meta property="og:url" content="$canon" />},
    qq{<meta property="og:image" content="$img" />};
  push @l, qq{<meta property="og:image:width" content="$dims[0]" />},
           qq{<meta property="og:image:height" content="$dims[1]" />} if @dims;
  push @l, qq{<meta property="og:image:alt" content="} . encode_attr($alt) . qq{" />},
    qq{<meta name="twitter:card" content="summary_large_image" />},
    qq{<meta name="twitter:title" content="} . encode_attr($title) . qq{" />},
    qq{<meta name="twitter:description" content="$desc" />},
    qq{<meta name="twitter:image" content="$img" />};
  if ($h1 ne '') {
    push @l, '<script type="application/ld+json">' . ordered_json({
      '@context' => 'https://schema.org', '@type' => 'BreadcrumbList',
      'itemListElement' => [
        { '@type' => 'ListItem', 'position' => 1, 'name' => 'Home',   'item' => "$SITE/" },
        { '@type' => 'ListItem', 'position' => 2, 'name' => 'Guides', 'item' => $HUB_URL },
        { '@type' => 'ListItem', 'position' => 3, 'name' => decode_entities($h1), 'item' => "$SITE/$PSEO_DIR/$slug.html" },
      ] }, [qw(@context @type itemListElement)]) . '</script>';
  }
  # Shared component CSS lives in /assets/css/pseo.css; it is inlined here
  # only on pages that do not load that stylesheet (other tool templates).
  my $css = $$h =~ m{href="\Q$CSS_HREF\E"} ? '' : $COMPONENT_CSS;
  $css .= '.pseo-page{padding-top:7rem}' if $$h =~ /<main class="pseo-page"/;
  push @l, ($css ne '' ? "<style>$css</style>" : ()), '<!-- pseo-fix:end -->';
  my $block = join("\n", @l) . "\n";
  $$h =~ s{(</head>)}{$block$1}i;
}
