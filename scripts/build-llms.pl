#!/usr/bin/env perl
# Regenerates llms.txt: who ProcessClean is, what it supplies (as listed on
# brykonchem.com),
# contact details and a "Guides" list of every real pSEO page (forwarding
# pages are skipped), so the file stays current as pages are published.
# Run from the repo root:  perl scripts/build-llms.pl
use strict;
use warnings;
use utf8;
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

> ProcessClean is a brand of Brykonchem India Pvt. Ltd., a manufacturer of process cleaning, hygiene and water treatment chemicals in Mulshi, Pune, India. It supplies CIP and membrane cleaning chemicals, RO care, boiler, cooling water and effluent treatment chemicals, and hygiene and housekeeping products to food, dairy, beverage, brewery, industrial, hospitality and facility customers, starting from the application rather than the chemical.

## What ProcessClean supplies

Product ranges as listed on https://brykonchem.com/:

- CIP chemicals (ABLUTE™): alkaline cleaners, acid cleaning and descaling for food, dairy and beverage equipment (milkstone, beerstone, mineral scale), foam and open-plant cleaners, heavy-duty and multipurpose cleaners, process sanitisers, cleaning performance enhancers and hand hygiene (https://brykonchem.com/cip-chemicals/)
- Membrane cleaning (MemSafe™): alkaline, acid and enzymatic membrane cleaners and membrane preservation for RO, UF and NF (https://brykonchem.com/membrane-performance-solutions/)
- RO membrane treatment and care (MEMSAFE™): antiscalant, high-silica scale control, RO cleaners, dechlorination, biocide and preservative (https://brykonchem.com/ro-membrane-treatment-care-solutions/)
- Boiler water treatment (BRYKON™): oxygen scavenger, internal treatment for scale and deposit control, alkalinity and pH, amine condensate treatment (https://brykonchem.com/boiler-water-treatment-solutions/)
- Cooling water treatment (BRYKON™): corrosion control, scale and deposit control, microbiological control, biodispersant (https://brykonchem.com/cooling-water-performance-solutions/)
- Effluent and wastewater treatment (BRYKON™): organic coagulant, anionic and cationic flocculants (https://brykonchem.com/effluent-wastewater-treatment-solutions/)
- Hygiene and housekeeping (BRYKLEEN™, PRISTINEPRO™ range): bathroom, toilet, glass, carpet, dishwash and car-care cleaners (https://brykonchem.com/hygiene-sanitation-solutions/)
- Conveyor lubrication (DRYSLIDE™ 240) (https://brykonchem.com/cip-chemicals/hygiene-process-support/)
- Custom formulations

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

- [Home]($SITE/): Process cleaning, hygiene and water treatment chemicals from ProcessClean by Brykonchem
- [CIP solutions]($SITE/#solution-cip)
- [Membrane cleaning and RO care (RO, UF, NF)]($SITE/#solution-membrane)
- [Cooling water treatment]($SITE/#solution-cooling-water)
- [Boiler water treatment]($SITE/#solution-boiler)
- [Effluent and wastewater treatment]($SITE/#solution-effluent)
- [Hygiene and sanitation]($SITE/#solution-hygiene-sanitation)
- [Facility, hotel and canteen cleaning]($SITE/#solution-facility)
- [Custom formulations]($SITE/#solution-custom)
- [Guides]($HUB_URL): All process cleaning, hygiene and water treatment guides on one page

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
