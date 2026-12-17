<?xml version="1.0" encoding="UTF-8"?>
<!-- Read supported EAD into a canonical record. The namespace registry
     currently admits EAD2002 and EAD3; shared mappings handle both. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs car m">

  <!-- Entry points reuse source detection through this reader. -->
  <xsl:include href="../lib/source-kind.xsl"/>
  <xsl:preserve-space elements="*:unittitle *:title"/>
  <xsl:mode name="m:ead-component-title" on-no-match="text-only-copy"/>

  <xsl:function name="m:ead-first-text" as="xs:string">
    <xsl:param name="nodes" as="node()*"/>
    <xsl:sequence select="normalize-space(string(($nodes[normalize-space(string(.)) != ''])[1]))"/>
  </xsl:function>

  <!-- The ArchivesSpace resource URI already present in an EAD export. archdesc/@altrender is
       where ArchivesSpace puts it; eadid/@url and recordid/@instanceurl are checked after it
       for EAD from other sources, guarded by the pattern. Same order as the engine's
       records._ead_resource_uri, so both surfaces choose the same candidate. -->
  <xsl:function name="m:ead-aspace-resource-uri" as="xs:string">
    <xsl:param name="candidates" as="item()*"/>
    <xsl:variable name="pattern" as="xs:string" select="'/repositories/[0-9]+/resources/[0-9]+'"/>
    <xsl:variable name="found" as="xs:string*">
      <xsl:for-each select="$candidates">
        <xsl:variable name="value" as="xs:string" select="normalize-space(string(.))"/>
        <xsl:if test="matches($value, $pattern)">
          <xsl:sequence select="replace($value, concat('^.*?(', $pattern, ').*$'), '$1')"/>
        </xsl:if>
      </xsl:for-each>
    </xsl:variable>
    <xsl:sequence select="($found, '')[1]"/>
  </xsl:function>

  <xsl:function name="m:ead-date-display" as="xs:string">
    <xsl:param name="date" as="element()?"/>
    <xsl:choose>
      <xsl:when test="empty($date)">
        <xsl:sequence select="''"/>
      </xsl:when>
      <xsl:when test="$date/self::*:unitdatestructured[normalize-space(@altrender)]">
        <xsl:sequence select="normalize-space($date/@altrender)"/>
      </xsl:when>
      <xsl:when test="$date/*[local-name() = 'datesingle']">
        <xsl:sequence select="m:ead-first-text($date/*[local-name() = 'datesingle'])"/>
      </xsl:when>
      <xsl:when test="$date/*[local-name() = 'daterange']">
        <xsl:sequence select="string-join((m:ead-first-text($date/*[local-name() = 'daterange']/*[local-name() = 'fromdate']), m:ead-first-text($date/*[local-name() = 'daterange']/*[local-name() = 'todate']))[. != ''], '-')"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:sequence select="normalize-space(string($date))"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="m:ead-date-normal" as="xs:string">
    <xsl:param name="date" as="element()?"/>
    <xsl:choose>
      <xsl:when test="empty($date)">
        <xsl:sequence select="''"/>
      </xsl:when>
      <xsl:when test="$date/@normal">
        <xsl:sequence select="normalize-space(string($date/@normal))"/>
      </xsl:when>
      <xsl:when test="$date/*[local-name() = 'datesingle']/@standarddate">
        <xsl:sequence select="normalize-space(string($date/*[local-name() = 'datesingle'][1]/@standarddate))"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:variable name="from" select="normalize-space(string($date//*[local-name() = 'fromdate'][1]/@standarddate))"/>
        <xsl:variable name="to" select="normalize-space(string($date//*[local-name() = 'todate'][1]/@standarddate))"/>
        <xsl:sequence select="if ($from != '' and $to != '') then concat($from, '/', $to) else $from"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="m:ead-note-type" as="xs:string">
    <xsl:param name="note" as="element()"/>
    <xsl:sequence select="local-name($note)"/>
  </xsl:function>

  <xsl:function name="m:ead-is-component" as="xs:boolean">
    <xsl:param name="node" as="node()"/>
    <xsl:sequence select="$node instance of element() and (local-name($node) = 'c' or matches(local-name($node), '^c\d+$'))"/>
  </xsl:function>

  <!-- Map an EAD access-point element name onto the canonical facet keys used
       across the project (see vocab-controlaccess-facets.json). -->
  <xsl:function name="m:ead-access-facet" as="xs:string">
    <xsl:param name="name" as="xs:string"/>
    <xsl:sequence select="
      if ($name = 'persname') then 'person'
      else if ($name = 'famname') then 'family'
      else if ($name = 'corpname') then 'corporate_body'
      else if ($name = 'geogname') then 'place'
      else if ($name = 'genreform') then 'genre'
      else $name
    "/>
  </xsl:function>

  <xsl:template name="m:ead-to-canonical" as="element(car:record)">
    <xsl:param name="ead-root" as="element()"/>
    <xsl:param name="source-name" as="xs:string" select="'ead source'"/>
    <xsl:param name="generated-at" as="xs:string" select="''"/>
    <xsl:variable name="archdesc" select="$ead-root/*[local-name() = 'archdesc']" as="element()?"/>
    <xsl:variable name="did" select="$archdesc/*[local-name() = 'did']" as="element()?"/>
    <xsl:if test="empty($did)">
      <xsl:message terminate="yes">EAD has no archdesc/did collection description.</xsl:message>
    </xsl:if>
    <xsl:variable name="title" select="m:ead-first-text(($did/*[local-name() = 'unittitle'], $ead-root/*[local-name() = 'control']/*[local-name() = 'filedesc']/*[local-name() = 'titlestmt']/*[local-name() = 'titleproper'][1]))" as="xs:string"/>
    <car:record schema-version="1" generated-at="{if ($generated-at != '') then $generated-at else string(current-dateTime())}">
      <car:provenance>
        <car:source kind="{m:ead-kind-of($ead-root)}" uri="{$source-name}">
          <xsl:variable name="agency" select="m:ead-first-text(($ead-root/*:control/*:maintenanceagency/*:agencycode, $ead-root/*:eadheader/*:eadid/@mainagencycode))"/>
          <xsl:variable name="language" select="m:ead-first-text(($ead-root/*:control/*:languagedeclaration/*:language/@langcode, $ead-root/*:eadheader/*:profiledesc/*:langusage/*:language/@langcode))"/>
          <xsl:if test="$agency"><xsl:attribute name="agency-code" select="replace($agency, '^US-', '')"/></xsl:if>
          <xsl:if test="$language"><xsl:attribute name="description-language" select="$language"/></xsl:if>
        </car:source>
        <car:generator name="ead-to-canonical-adapter" version="0.1"/>
      </car:provenance>
      <car:resource>
        <xsl:variable name="call-number" select="m:ead-first-text($did/*[local-name() = 'unitid'])" as="xs:string"/>
        <xsl:variable name="ead-identifier" select="m:ead-first-text(($ead-root/*[local-name() = 'eadheader']/*[local-name() = 'eadid'], $ead-root/*[local-name() = 'control']/*[local-name() = 'recordid']))" as="xs:string"/>
        <xsl:variable name="identifier" select="($call-number[. != ''], $ead-identifier)[1]" as="xs:string"/>
        <xsl:if test="$identifier != ''">
          <car:identifier kind="local" primary="true"><xsl:value-of select="$identifier"/></car:identifier>
        </xsl:if>
        <xsl:if test="$call-number != ''">
          <car:identifier kind="call-number"><xsl:value-of select="$call-number"/></car:identifier>
        </xsl:if>
        <xsl:if test="$ead-identifier != ''">
          <car:identifier kind="ead-id"><xsl:value-of select="$ead-identifier"/></car:identifier>
        </xsl:if>
        <xsl:variable name="aspace-resource-uri" as="xs:string" select="m:ead-aspace-resource-uri((
          $archdesc/@altrender,
          $ead-root/*[local-name() = 'eadheader']/*[local-name() = 'eadid']/@url,
          $ead-root/*[local-name() = 'control']/*[local-name() = 'recordid']/@instanceurl))"/>
        <xsl:if test="$aspace-resource-uri != ''">
          <car:identifier kind="aspace-resource-uri"><xsl:value-of select="$aspace-resource-uri"/></car:identifier>
        </xsl:if>
        <car:title kind="primary"><xsl:value-of select="if ($title != '') then $title else '[Untitled collection]'"/></car:title>
        <xsl:variable name="maintenance" select="$ead-root/*:control/*:maintenanceagency"/>
        <xsl:variable name="repository" select="($did/*:repository, $maintenance/*:agencyname, $ead-root/*:control/*:filedesc/*:publicationstmt/*:publisher)[normalize-space()][1]"/>
        <xsl:if test="$repository">
          <car:repository code="" source="{local-name($repository)}">
            <xsl:variable name="country" select="m:ead-first-text(($did/*:unitid/@countrycode, $ead-root/*:eadheader/*:eadid/@countrycode,
              $maintenance[normalize-space(*:agencyname) = normalize-space($repository)]/@countrycode))"/>
            <xsl:if test="$country"><xsl:attribute name="country" select="$country"/></xsl:if>
            <xsl:value-of select="normalize-space($repository)"/>
          </car:repository>
        </xsl:if>
        <xsl:variable name="creator" select="m:ead-first-text($did/*[local-name() = 'origination']/*[local-name() = ('persname', 'famname', 'corpname', 'name')])" as="xs:string"/>
        <xsl:if test="$creator != ''">
          <car:origination kind="creator"><xsl:value-of select="$creator"/></car:origination>
        </xsl:if>
        <xsl:for-each select="$did/*[local-name() = ('unitdate', 'unitdatestructured')]">
          <xsl:call-template name="m:ead-date-to-canonical">
            <xsl:with-param name="date" select="."/>
          </xsl:call-template>
        </xsl:for-each>
        <xsl:for-each select="$did/*[local-name() = ('physdesc', 'physdescstructured')]">
          <car:extent kind="spaceoccupied">
            <car:display><xsl:value-of select="if (*[local-name() = 'extent']) then string-join(*[local-name() = 'extent']/normalize-space(string(.))[. != ''], '; ') else if (*) then string-join(*/normalize-space(string(.))[. != ''], ' ') else normalize-space(string(.))"/></car:display>
          </car:extent>
        </xsl:for-each>
        <xsl:for-each select="$did/*:langmaterial">
          <xsl:for-each select=".//*:language[not(ancestor::*:descriptivenote)]">
            <car:language>
              <xsl:if test="normalize-space(@langcode)"><xsl:attribute name="code" select="normalize-space(@langcode)"/></xsl:if>
              <xsl:value-of select="normalize-space(.)"/>
            </car:language>
          </xsl:for-each>
          <xsl:if test="not(.//*:language) and normalize-space(.)">
            <car:language><xsl:value-of select="normalize-space(.)"/></car:language>
          </xsl:if>
        </xsl:for-each>
        <xsl:for-each select="$did/*:langmaterial">
          <xsl:variable name="inline" select="node()[self::text() or self::*[not(self::*:p or self::*:descriptivenote)]]"/>
          <xsl:variable name="paragraphs" select="*:p[normalize-space()] | *:descriptivenote/*:p[normalize-space()]"/>
          <xsl:if test="$inline[self::text()][normalize-space()] or $paragraphs or .//*:language[not(@langcode)][normalize-space()]">
            <car:note type="langmaterial">
              <xsl:if test="$inline[self::text()][normalize-space()] or (empty($paragraphs) and $inline/descendant-or-self::*:language[not(@langcode)][normalize-space()])">
                <car:p><xsl:value-of select="normalize-space(string-join($inline, ''))"/></car:p>
              </xsl:if>
              <xsl:for-each select="$paragraphs"><car:p><xsl:value-of select="normalize-space(.)"/></car:p></xsl:for-each>
            </car:note>
          </xsl:if>
        </xsl:for-each>
        <xsl:for-each select="($did/*[local-name() = 'abstract'], $archdesc/*[local-name() = ('bioghist', 'scopecontent', 'arrangement', 'accessrestrict', 'userestrict', 'acqinfo', 'processinfo', 'prefercite')])">
          <xsl:call-template name="m:ead-note-to-canonical">
            <xsl:with-param name="note" select="."/>
          </xsl:call-template>
        </xsl:for-each>
        <xsl:variable name="access-points"
          select="$archdesc/*[local-name() = 'controlaccess']//*[local-name() = ('persname', 'famname', 'corpname', 'subject', 'geogname', 'genreform', 'occupation')][normalize-space(string(.)) != '']"
          as="element()*"/>
        <xsl:if test="exists($access-points)">
          <car:controlaccess>
            <xsl:for-each select="$access-points">
              <xsl:element name="car:{local-name(.)}">
                <xsl:attribute name="facet" select="m:ead-access-facet(local-name(.))"/>
                <xsl:if test="normalize-space(string(@source)) != ''">
                  <xsl:attribute name="authority" select="normalize-space(string(@source))"/>
                </xsl:if>
                <xsl:if test="normalize-space(string(@authfilenumber)) != ''">
                  <xsl:attribute name="authfilenumber" select="normalize-space(string(@authfilenumber))"/>
                </xsl:if>
                <xsl:value-of select="normalize-space(string(.))"/>
              </xsl:element>
            </xsl:for-each>
          </car:controlaccess>
        </xsl:if>
        <xsl:apply-templates select="$archdesc/*[local-name() = 'dsc']/*[m:ead-is-component(.)]" mode="m:ead-component-to-canonical"/>
      </car:resource>
    </car:record>
  </xsl:template>


  <!-- Extent measure of a physdesc or physdescstructured: (quantity, unit) when it has one.
       EAD3 states both. EAD2002 states them in the spaceoccupied extent text, for example "10.5 Linear Feet". -->
  <xsl:function name="m:ead-extent-unit" as="xs:string">
    <xsl:param name="unit" as="xs:string"/>
    <xsl:sequence select="replace(replace(lower-case(normalize-space($unit)), '[^a-z0-9]+', '_'), '^_+|_+$', '')"/>
  </xsl:function>

  <xsl:function name="m:ead-extent-measure" as="xs:string*">
    <xsl:param name="pd" as="element()"/>
    <xsl:choose>
      <xsl:when test="local-name($pd) = 'physdescstructured'">
        <xsl:variable name="q" select="normalize-space(string($pd/*[local-name() = 'quantity'][1]))" as="xs:string"/>
        <xsl:variable name="u" select="normalize-space(string($pd/*[local-name() = 'unittype'][1]))" as="xs:string"/>
        <xsl:sequence select="if ($q != '' and $u != '') then ($q, m:ead-extent-unit($u)) else ()"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:variable name="t" select="normalize-space(string(($pd/*[local-name() = 'extent'][contains(@altrender, 'spaceoccupied')])[1]))" as="xs:string"/>
        <xsl:sequence select="if (matches($t, '^[0-9]+(\.[0-9]+)?\s+\S'))
          then (replace($t, '^([0-9]+(\.[0-9]+)?)\s+.*$', '$1'), m:ead-extent-unit(replace($t, '^[0-9]+(\.[0-9]+)?\s+(.*)$', '$2')))
          else ()"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="m:ead-extent-portion" as="xs:string">
    <xsl:param name="pd" as="element()"/>
    <xsl:variable name="v" select="lower-case(normalize-space(string(($pd/@coverage, $pd/@altrender)[1])))" as="xs:string"/>
    <xsl:sequence select="if ($v = 'part') then 'part' else 'whole'"/>
  </xsl:function>

  <xsl:template name="m:ead-controlaccess">
    <xsl:param name="points" as="element()*"/>
    <xsl:if test="exists($points)">
      <car:controlaccess>
        <xsl:for-each select="$points">
          <xsl:element name="car:{local-name(.)}">
            <xsl:attribute name="facet" select="m:ead-access-facet(local-name(.))"/>
            <xsl:if test="normalize-space(string(@source)) != ''">
              <xsl:attribute name="authority" select="normalize-space(string(@source))"/>
            </xsl:if>
            <xsl:if test="normalize-space(string(@authfilenumber)) != ''">
              <xsl:attribute name="authfilenumber" select="normalize-space(string(@authfilenumber))"/>
            </xsl:if>
            <xsl:value-of select="normalize-space(string(.))"/>
          </xsl:element>
        </xsl:for-each>
      </car:controlaccess>
    </xsl:if>
  </xsl:template>

  <xsl:template name="m:ead-date-to-canonical">
    <xsl:param name="date" as="element()"/>
    <car:date type="{string(($date/@type, $date/@unitdatetype, 'inclusive')[1])}">
      <xsl:if test="$date/@label[normalize-space()]">
        <xsl:attribute name="label" select="normalize-space($date/@label)"/>
      </xsl:if>
      <xsl:variable name="certainty" select="normalize-space(string(($date/@certainty, $date/*/@certainty, $date/*/*/@certainty)[1]))" as="xs:string"/>
      <xsl:if test="$certainty != ''">
        <xsl:attribute name="certainty" select="$certainty"/>
      </xsl:if>
      <xsl:variable name="normal" select="m:ead-date-normal($date)" as="xs:string"/>
      <xsl:if test="$normal != ''">
        <xsl:attribute name="normal" select="$normal"/>
      </xsl:if>
      <car:display><xsl:value-of select="m:ead-date-display($date)"/></car:display>
    </car:date>
  </xsl:template>

  <xsl:template name="m:ead-note-to-canonical">
    <xsl:param name="note" as="element()"/>
    <car:note type="{m:ead-note-type($note)}">
      <xsl:choose>
        <xsl:when test="$note/*[local-name() = 'p']">
          <xsl:for-each select="$note/*[local-name() = 'p']">
            <car:p><xsl:value-of select="normalize-space(string(.))"/></car:p>
          </xsl:for-each>
        </xsl:when>
        <xsl:otherwise>
          <car:p><xsl:value-of select="normalize-space(string($note))"/></car:p>
        </xsl:otherwise>
      </xsl:choose>
    </car:note>
  </xsl:template>

  <xsl:template match="*:title[normalize-space()]" mode="m:ead-component-title">
    <car:inline type="title"><xsl:value-of select="."/></car:inline>
  </xsl:template>

  <xsl:template match="*" mode="m:ead-component-to-canonical">
    <xsl:variable name="component" select="." as="element()"/>
    <xsl:variable name="did" select="$component/*[local-name() = 'did'][1]" as="element()?"/>
    <!-- Unique document-order index so projections can mint valid component and
         container xs:IDs (row-N / tc-row-N) from an EAD source, just as the CSV
         path uses the spreadsheet row number. -->
    <xsl:variable name="row" as="xs:integer">
      <xsl:number level="any" count="*[m:ead-is-component(.)]"/>
    </xsl:variable>
    <car:component level="{if ($component/@level) then string($component/@level) else local-name($component)}" source-row="{$row}">
      <xsl:if test="normalize-space(string($component/@otherlevel)) != ''">
        <xsl:attribute name="otherlevel" select="normalize-space(string($component/@otherlevel))"/>
      </xsl:if>
      <xsl:if test="$component/@id">
        <car:identifier kind="component-id"><xsl:value-of select="$component/@id"/></car:identifier>
      </xsl:if>
      <xsl:variable name="unitid" select="m:ead-first-text($did/*[local-name() = 'unitid'])" as="xs:string"/>
      <xsl:if test="$unitid != ''">
        <car:identifier kind="unitid"><xsl:value-of select="$unitid"/></car:identifier>
      </xsl:if>
      <car:title kind="primary">
        <xsl:variable name="title" select="$did/*:unittitle[normalize-space()][1]"/>
        <xsl:choose>
          <xsl:when test="$title/descendant::*:title[normalize-space()]">
            <xsl:apply-templates select="$title/node()" mode="m:ead-component-title"/>
          </xsl:when>
          <xsl:when test="$title"><xsl:value-of select="normalize-space($title)"/></xsl:when>
          <xsl:otherwise><xsl:text>[untitled component]</xsl:text></xsl:otherwise>
        </xsl:choose>
      </car:title>
      <xsl:for-each select="$did/*[local-name() = ('unitdate', 'unitdatestructured')]">
        <xsl:call-template name="m:ead-date-to-canonical">
          <xsl:with-param name="date" select="."/>
        </xsl:call-template>
      </xsl:for-each>
      <xsl:for-each select="$did/*[local-name() = ('physdesc', 'physdescstructured')]">
        <xsl:variable name="pd" select="." as="element()"/>
        <xsl:variable name="measure" select="m:ead-extent-measure($pd)" as="xs:string*"/>
        <xsl:variable name="summary" as="xs:string" select="
          if (local-name($pd) = 'physdescstructured')
          then normalize-space(string(($pd/following-sibling::*[1][local-name() = 'physdesc'][@localtype = 'container_summary'])[1]))
          else normalize-space(string(($pd/*[local-name() = 'extent'][contains(@altrender, 'carrier')])[1]))"/>
        <xsl:variable name="details" as="xs:string" select="if ($pd/@altrender and local-name($pd) = 'physdesc') then normalize-space(string(($pd/*[local-name() = 'physfacet'])[1])) else ''"/>
        <xsl:variable name="dimensions" as="xs:string" select="if ($pd/@altrender and local-name($pd) = 'physdesc') then normalize-space(string(($pd/*[local-name() = 'dimensions'])[1])) else ''"/>
        <car:extent kind="spaceoccupied">
          <xsl:if test="exists($measure)">
            <xsl:attribute name="portion" select="m:ead-extent-portion($pd)"/>
            <car:quantity><xsl:value-of select="$measure[1]"/></car:quantity>
            <car:unit><xsl:value-of select="$measure[2]"/></car:unit>
          </xsl:if>
          <car:display><xsl:value-of select="if (*[local-name() = 'extent']) then string-join(*[local-name() = 'extent']/normalize-space(string(.))[. != ''], '; ') else if (*) then string-join(*/normalize-space(string(.))[. != ''], ' ') else normalize-space(string(.))"/></car:display>
          <xsl:if test="exists($measure) and $summary != ''"><car:summary><xsl:value-of select="$summary"/></car:summary></xsl:if>
          <xsl:if test="exists($measure) and $details != ''"><car:physical-details><xsl:value-of select="$details"/></car:physical-details></xsl:if>
          <xsl:if test="exists($measure) and $dimensions != ''"><car:dimensions><xsl:value-of select="$dimensions"/></car:dimensions></xsl:if>
        </car:extent>
      </xsl:for-each>
      <xsl:for-each select="$did/*[local-name() = 'langmaterial']">
        <xsl:variable name="lm" select="." as="element()"/>
        <xsl:for-each select="$lm//*[local-name() = 'language']">
          <car:language>
            <xsl:if test="normalize-space(string(@langcode)) != ''"><xsl:attribute name="code" select="normalize-space(string(@langcode))"/></xsl:if>
            <xsl:if test="normalize-space(string(@scriptcode)) != ''"><xsl:attribute name="script" select="normalize-space(string(@scriptcode))"/></xsl:if>
            <xsl:value-of select="normalize-space(string(.))"/>
          </car:language>
        </xsl:for-each>
      </xsl:for-each>
      <xsl:for-each select="$did/*[local-name() = 'container']">
        <xsl:variable name="barcode" as="xs:string" select="
          if (@parent) then ''
          else if (normalize-space(string(@containerid)) != '') then normalize-space(string(@containerid))
          else if (matches(string(@label), '\[[0-9A-Za-z]+\]\s*$')) then replace(string(@label), '^.*\[([0-9A-Za-z]+)\]\s*$', '$1')
          else ''"/>
        <car:container kind="{if (not(@parent)) then 'top' else if (../*[local-name() = 'container'][@id = current()/@parent]/@parent) then 'third' else 'child'}" type="{if (@type) then string(@type) else if (@localtype) then string(@localtype) else 'container'}">
          <xsl:if test="$barcode != ''"><xsl:attribute name="barcode" select="$barcode"/></xsl:if>
          <xsl:if test="not(@parent) and normalize-space(replace(string(@label), '\s*[\[(].*$', '')) != ''"><xsl:attribute name="label" select="normalize-space(replace(string(@label), '\s*[\[(].*$', ''))"/></xsl:if>
          <xsl:value-of select="normalize-space(string(.))"/>
        </car:container>
      </xsl:for-each>
      <!-- The first digital object of the component: a dao, an EAD3 daoset, or an EAD2002 daogrp.
           Its link is the file version shown in a new window or, failing that, the text-html version.
           Its thumbnail is the image-thumbnail version. -->
      <xsl:for-each select="$did/*[local-name() = ('dao', 'daoset', 'daogrp')][1]">
        <xsl:variable name="object" select="." as="element()"/>
        <xsl:variable name="members" select="if (local-name() = 'dao') then . else *[local-name() = ('dao', 'daoloc')]" as="element()*"/>
        <xsl:variable name="thumb" select="($members[lower-case(string((@*[local-name() = ('linkrole', 'role')])[1])) = 'image-thumbnail'])[1]" as="element()?"/>
        <xsl:variable name="others" select="$members except $thumb" as="element()*"/>
        <xsl:variable name="link" select="($others[lower-case(string(@*[local-name() = 'show'])) = 'new'], $others[lower-case(string((@*[local-name() = ('linkrole', 'role')])[1])) = 'text-html'], $others)[1]" as="element()?"/>
        <xsl:variable name="title" as="xs:string?" select="(
          normalize-space(string(($object/*[local-name() = ('descriptivenote', 'daodesc')])[1])),
          normalize-space(string($object/@*[local-name() = 'title'])),
          normalize-space(string(($link/@*[local-name() = ('linktitle', 'title')])[1])))[. != ''][1]"/>
        <xsl:variable name="identifier" as="xs:string?" select="(for $d in ($link, $members) return normalize-space(string($d/@identifier)))[. != ''][1]"/>
        <xsl:variable name="href" select="normalize-space(string($link/@*[local-name() = 'href']))" as="xs:string"/>
        <xsl:variable name="thumbnail" select="normalize-space(string($thumb/@*[local-name() = 'href']))" as="xs:string"/>
        <car:digitalobject>
          <xsl:if test="exists($identifier)"><xsl:attribute name="identifier" select="$identifier"/></xsl:if>
          <xsl:if test="exists($title)"><xsl:attribute name="title" select="$title"/></xsl:if>
          <xsl:if test="$href != ''"><xsl:attribute name="href" select="$href"/></xsl:if>
          <xsl:if test="$thumbnail != ''"><xsl:attribute name="thumbnail" select="$thumbnail"/></xsl:if>
        </car:digitalobject>
      </xsl:for-each>
      <xsl:for-each select="$component/*[local-name() = ('scopecontent', 'accessrestrict', 'userestrict', 'acqinfo', 'prefercite', 'processinfo', 'bioghist', 'arrangement', 'phystech', 'odd', 'relatedmaterial', 'separatedmaterial', 'custodhist'), $did/*[local-name() = 'abstract']]">
        <xsl:call-template name="m:ead-note-to-canonical">
          <xsl:with-param name="note" select="."/>
        </xsl:call-template>
      </xsl:for-each>
      <xsl:for-each select="$did/*[local-name() = 'langmaterial']">
        <xsl:variable name="note-text" as="xs:string" select="
          if (*[local-name() = 'descriptivenote']) then normalize-space(string(*[local-name() = 'descriptivenote'][1]))
          else if (not(*[local-name() = 'language'])) then normalize-space(string(.))
          else ''"/>
        <xsl:if test="$note-text != ''">
          <car:note type="langmaterial"><car:p><xsl:value-of select="$note-text"/></car:p></car:note>
        </xsl:if>
      </xsl:for-each>
      <xsl:for-each select="$did/*[local-name() = 'physdesc'][not(@altrender)][not(@localtype = 'container_summary')]">
        <xsl:choose>
          <xsl:when test="*[local-name() = ('dimensions', 'physfacet')]">
            <xsl:for-each select="*[local-name() = ('dimensions', 'physfacet')]">
              <car:note type="{local-name(.)}"><car:p><xsl:value-of select="normalize-space(string(.))"/></car:p></car:note>
            </xsl:for-each>
          </xsl:when>
          <xsl:when test="not(*) and normalize-space(string(.)) != ''">
            <car:note type="{if (@localtype = ('dimensions', 'physfacet')) then string(@localtype) else 'dimensions'}"><car:p><xsl:value-of select="normalize-space(string(.))"/></car:p></car:note>
          </xsl:when>
        </xsl:choose>
      </xsl:for-each>
      <xsl:call-template name="m:ead-controlaccess">
        <xsl:with-param name="points" select="$component/*[local-name() = 'controlaccess']//*[local-name() = ('persname', 'famname', 'corpname', 'subject', 'geogname', 'genreform', 'occupation')][normalize-space(string(.)) != '']"/>
      </xsl:call-template>
      <xsl:apply-templates select="$component/*[m:ead-is-component(.)]" mode="m:ead-component-to-canonical"/>
    </car:component>
  </xsl:template>
</xsl:stylesheet>
