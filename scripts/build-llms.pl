#!/usr/bin/env perl
# Regenerates llms.txt: who ProcessClean is, what it does (cleaning only),
# contact details and a "Guides" list of every real pSEO page (forwarding
# pages are skipped), so the file stays current as pages are published.
# Run from the repo root:  perl scripts/build-llms.pl
use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use ProcessClean qw(
  $SITE $PSEO_DIR $HUB_URL $TEL $TEL_DISP $WA_NUM $WA_DISP $EMAIL
  slurp spew real_slugs page_info decode_entities ymd
);

my @guides;
for my $slug (real_slugs()) {
  my $i = page_info(slurp("$PSEO_DIR/$slug.html"));
  next if $i->{noindex};
  (my $title = decode_entities($i->{title})) =~ s/\s*\|\s*ProcessClean\s*$//;
  push @guides, {
    title => $title,
    url   => "$SITE/$PSEO_DIR/$slug.html",
    desc  => decode_entities($i->{desc}),
    date  => ymd($i->{dateModified}) || ymd($i->{datePublished}),
  };
}
@guides = sort { $b->{date} cmp $a->{date} || $a->{title} cmp $b->{title} } @guides;

my $out = <<"TXT";
# ProcessClean by Brykonchem

> ProcessClean is a brand of Brykonchem India Pvt. Ltd., a manufacturer of process cleaning and hygiene chemicals in Mulshi, Pune, India. It supplies cleaning chemistry and application support to food, dairy, beverage, brewery, industrial, hospitality and facility customers, starting from the application rather than the chemical.

## What ProcessClean supplies

- CIP chemicals: alkaline cleaners, acid cleaners and descalers, passivation chemicals and CIP sanitisers
- Membrane cleaning chemicals for RO, UF and NF systems
- Boiler and cooling tower descaling and cleaning chemicals for planned cleans
- Bottle washer chemicals for beverage packaging lines
- Food, dairy, beverage and brewery plant cleaning, including foam and open-plant cleaning
- Sanitisers, disinfectants and hand hygiene products
- Floor, conveyor, surface and heavy-duty cleaners
- Hotel housekeeping, canteen and facility cleaning products
- Custom cleaning formulations

ProcessClean does not supply ongoing water-treatment dosing chemicals (boiler internal treatment, oxygen scavengers, scale or corrosion inhibitors, cooling water biocides, RO antiscalants), effluent or ETP chemicals, or conveyor lubricants.

## Company

- Brand: ProcessClean by Brykonchem (https://brykonchem.in/)
- Legal name and parent company: Brykonchem India Pvt. Ltd. (https://brykonchem.com/)
- Registered Office: A-406, Trademark Life Society, Shindewadi, Mulshi, Pune – 412115, Maharashtra, India
- Factory: Gat No. 303, Ghotawade, Taluka – Mulshi, Pune – 412115, Maharashtra, India

## Contact

- Phone: [$TEL_DISP](tel:$TEL)
- WhatsApp: [$WA_DISP](https://wa.me/$WA_NUM)
- Email: [$EMAIL](mailto:$EMAIL)
- Enquiry form: [$SITE/#contact-cta]($SITE/#contact-cta)

## Main pages

- [Home]($SITE/): Process cleaning and hygiene chemicals from ProcessClean by Brykonchem
- [CIP solutions]($SITE/#solution-cip)
- [Membrane cleaning (RO, UF, NF)]($SITE/#solution-membrane)
- [Boiler and cooling tower descaling]($SITE/#solution-descaling)
- [Hygiene and sanitation]($SITE/#solution-hygiene-sanitation)
- [Facility, hotel and canteen cleaning]($SITE/#solution-facility)
- [Custom formulations]($SITE/#solution-custom)
- [Process cleaning guides]($HUB_URL): All guides on one page

## Guides

TXT
$out .= join '', map { "- [$_->{title}]($_->{url}): $_->{desc}\n" } @guides;
$out .= <<"TXT";

## Optional

- [Sitemap]($SITE/sitemap.xml)
- [Guides sitemap]($SITE/pseo-sitemap.xml)
TXT

print spew('llms.txt', $out) ? "Wrote llms.txt (" . scalar(@guides) . " guides).\n"
                             : "llms.txt already up to date (" . scalar(@guides) . " guides).\n";
