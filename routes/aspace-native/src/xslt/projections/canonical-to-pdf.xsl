<?xml version="1.0" encoding="UTF-8"?>
<!-- Project a canonical record to XSL-FO. Missing descriptive
     sections are skipped; component-only input still has a title and contents. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:fo="http://www.w3.org/1999/XSL/Format"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs car m">

  <xsl:output method="xml" indent="yes" encoding="UTF-8" suppress-indentation="fo:wrapper"/>
  <xsl:strip-space elements="*"/>

  <xsl:variable name="ink" select="'#111111'"/>
  <xsl:variable name="muted" select="'#333333'"/>
  <xsl:variable name="rule" select="'#111111'"/>
  <xsl:variable name="line" select="'#cccccc'"/>
  <xsl:variable name="serif" select="'Times, serif'"/>
  <xsl:variable name="sans" select="'Helvetica, sans-serif'"/>

  <!-- Data-driven repository lookup and the Beinecke title-page image. Both resolve
       relative to this stylesheet so they travel with the versioned runtime. -->
  <xsl:variable name="m:repositories" as="map(*)*"
    select="json-doc(resolve-uri('../../vocabularies/repositories.json', static-base-uri()))?repositories?*"/>
  <xsl:variable name="m:beinecke-image" as="xs:string"
    select="string(resolve-uri('../../assets/beinecke-building.jpeg', static-base-uri()))"/>

  <xsl:function name="m:capitalize" as="xs:string">
    <xsl:param name="s" as="xs:string"/>
    <xsl:sequence select="concat(upper-case(substring($s, 1, 1)), substring($s, 2))"/>
  </xsl:function>

  <xsl:function name="m:display-extent" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="replace(normalize-space($value), '_', ' ')"/>
  </xsl:function>

  <xsl:function name="m:record-title" as="xs:string">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:variable name="raw" select="normalize-space(string(($record/car:resource/car:title[@kind = 'primary'], $record/car:resource/car:title)[1]))" as="xs:string"/>
    <xsl:variable name="without-prefix" select="replace($raw, '^Temporary import for\s+', '')" as="xs:string"/>
    <xsl:variable name="cleaned" select="normalize-space(replace($without-prefix, '\s*\(TEMP-[^)]+\)\s*$', ''))" as="xs:string"/>
    <xsl:sequence select="if ($cleaned != '') then $cleaned else if ($raw != '') then $raw else '[Untitled collection]'"/>
  </xsl:function>

  <xsl:function name="m:status-label" as="xs:string">
    <xsl:param name="status" as="xs:string"/>
    <xsl:sequence select="if (lower-case($status) = 'published') then 'Finding Aid' else 'Review Only'"/>
  </xsl:function>

  <xsl:function name="m:section-title" as="xs:string">
    <xsl:param name="note" as="element(car:note)"/>
    <xsl:variable name="name" select="string($note/@type)" as="xs:string"/>
    <xsl:sequence select="
      if ($note/car:head) then normalize-space(string($note/car:head[1]))
      else if ($name = 'abstract') then 'Abstract'
      else if ($name = 'scopecontent') then 'Scope and Contents'
      else if ($name = 'accessrestrict') then 'Conditions Governing Access'
      else if ($name = 'userestrict') then 'Conditions Governing Use'
      else if ($name = 'acqinfo') then 'Immediate Source of Acquisition'
      else if ($name = 'prefercite') then 'Preferred Citation'
      else if ($name = 'processinfo') then 'Processing Information'
      else if ($name = 'bioghist') then 'Biographical / Historical'
      else if ($name = 'arrangement') then 'Arrangement'
      else if ($name = 'phystech') then 'Physical / Technical Requirements'
      else if ($name = 'odd') then 'General'
      else m:capitalize(replace($name, '([a-z])([A-Z])', '$1 $2'))
    "/>
  </xsl:function>

  <xsl:function name="m:component-unitid" as="xs:string">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:sequence select="normalize-space(string($component/car:identifier[@kind = 'unitid'][1]))"/>
  </xsl:function>

  <xsl:function name="m:component-title" as="xs:string">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:sequence select="normalize-space(string(($component/car:title[@kind = 'primary'], $component/car:title)[1]))"/>
  </xsl:function>

  <xsl:function name="m:component-dates" as="xs:string*">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:sequence select="$component/car:date/car:display ! normalize-space(string(.))"/>
  </xsl:function>

  <xsl:function name="m:component-extent" as="xs:string">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:sequence select="string-join(for $extent in $component/car:extent return
      if ($extent/car:display) then m:display-extent(string($extent/car:display))
      else m:display-extent(string-join(($extent/car:quantity, $extent/car:unit)[normalize-space(.) != ''], ' ')), '; ')"/>
  </xsl:function>

  <xsl:function name="m:component-container-summary" as="xs:string">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:variable name="instances" as="xs:string*">
      <xsl:for-each-group select="$component/car:container" group-starting-with="car:container[@kind = 'top']">
        <xsl:sequence select="string-join(for $container in current-group() return
          concat(m:capitalize(string($container/@type)), ' ', normalize-space(string($container))), ', ')"/>
      </xsl:for-each-group>
    </xsl:variable>
    <xsl:sequence select="string-join($instances, '; ')"/>
  </xsl:function>

  <xsl:function name="m:component-note-text" as="xs:string">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:sequence select="string-join(for $note in $component/car:note return string-join($note/car:p ! normalize-space(string(.)), ' '), ' ')"/>
  </xsl:function>

  <xsl:function name="m:component-flags" as="xs:string">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:variable name="flags" as="xs:string*">
      <xsl:if test="$component/@restrictions-apply = 'true'">
        <xsl:sequence select="'Restricted'"/>
      </xsl:if>
      <xsl:if test="$component/car:note[@type = 'phystech']">
        <xsl:sequence select="'Fragile'"/>
      </xsl:if>
    </xsl:variable>
    <xsl:sequence select="string-join($flags, ' &#183; ')"/>
  </xsl:function>

  <!-- ===== Finding-aid helpers ===== -->

  <!-- Resolve the repository entry by ArchivesSpace number, short code, or by
       matching the literal repository text against the long name. -->
  <xsl:function name="m:repository-entry" as="map(*)?">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:variable name="repo" select="$record/car:resource/car:repository[1]" as="element(car:repository)?"/>
    <xsl:variable name="code" select="normalize-space(string($repo/@code))" as="xs:string"/>
    <xsl:variable name="text" select="normalize-space(string($repo))" as="xs:string"/>
    <xsl:sequence select="(
      $m:repositories[string(?number) = $code][$code != ''],
      $m:repositories[string(?short) = $code][$code != ''],
      $m:repositories[lower-case(string(?long)) = lower-case($text)][$text != '']
    )[1]"/>
  </xsl:function>

  <xsl:function name="m:repository-display" as="xs:string">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:variable name="entry" select="m:repository-entry($record)" as="map(*)?"/>
    <xsl:variable name="text" select="normalize-space(string($record/car:resource/car:repository[1]))" as="xs:string"/>
    <xsl:sequence select="if (exists($entry)) then string($entry?long) else $text"/>
  </xsl:function>

  <xsl:function name="m:call-number" as="xs:string">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:sequence select="normalize-space(string((
      $record/car:resource/car:identifier[@primary = 'true'],
      $record/car:resource/car:identifier[@kind = 'local'],
      $record/car:resource/car:identifier)[1]))"/>
  </xsl:function>

  <xsl:function name="m:creators" as="xs:string*">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:sequence select="$record/car:resource/car:origination[@kind = 'creator'] ! normalize-space(string(.))"/>
  </xsl:function>

  <xsl:function name="m:resource-dates" as="xs:string">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:sequence select="string-join($record/car:resource/car:date/car:display ! normalize-space(string(.)), ', ')"/>
  </xsl:function>

  <xsl:function name="m:contents-heading" as="node()+">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:param name="ordinal" as="xs:integer"/>
    <xsl:variable name="level" select="string($component/@level)" as="xs:string"/>
    <xsl:variable name="unitid" select="m:component-unitid($component)" as="xs:string"/>
    <xsl:variable name="title" select="if (m:component-title($component) != '') then m:component-title($component) else '[untitled]'" as="xs:string"/>
    <xsl:choose>
      <xsl:when test="$level = 'series'">
        <xsl:value-of select="concat('Series ', if ($unitid != '') then $unitid else $ordinal, '. ')"/>
      </xsl:when>
      <xsl:when test="$level = 'subseries' and $unitid != ''">
        <xsl:value-of select="concat('Subseries ', $unitid, '. ')"/>
      </xsl:when>
    </xsl:choose>
    <!-- EAD supplies canonical title spans. Native CSV supplies literal markup. -->
    <xsl:choose>
      <xsl:when test="$component/car:title[1]/car:inline[@type = 'title']">
        <xsl:for-each select="$component/car:title[1]/node()">
          <xsl:choose>
            <xsl:when test="self::car:inline[@type = 'title']"><fo:inline font-style="italic"><xsl:value-of select="."/></fo:inline></xsl:when>
            <xsl:otherwise><xsl:value-of select="."/></xsl:otherwise>
          </xsl:choose>
        </xsl:for-each>
      </xsl:when>
      <xsl:when test="$component/ancestor::car:record/car:provenance/car:source/@kind = 'native-importer-csv'
                      and contains($title, '&lt;title&gt;')
                      and matches($title, '^([^&lt;&gt;]*&lt;title&gt;[^&lt;&gt;]+&lt;/title&gt;)+[^&lt;&gt;]*$')">
        <xsl:try>
          <xsl:for-each select="parse-xml-fragment($title)/node()">
            <xsl:choose>
              <xsl:when test="self::title"><fo:inline font-style="italic"><xsl:value-of select="."/></fo:inline></xsl:when>
              <xsl:otherwise><xsl:value-of select="."/></xsl:otherwise>
            </xsl:choose>
          </xsl:for-each>
          <xsl:catch errors="err:FODC0006" xmlns:err="http://www.w3.org/2005/xqt-errors">
            <xsl:value-of select="$title"/>
          </xsl:catch>
        </xsl:try>
      </xsl:when>
      <xsl:otherwise><xsl:value-of select="$title"/></xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <!-- FOP prints indentation inside mixed-content headings as whitespace. -->
  <xsl:function name="m:preserve-heading-spacing" as="element()">
    <xsl:param name="heading" as="element()"/>
    <xsl:choose>
      <xsl:when test="$heading/fo:inline[@font-style = 'italic']">
        <fo:wrapper><xsl:sequence select="$heading"/></fo:wrapper>
      </xsl:when>
      <xsl:otherwise><xsl:sequence select="$heading"/></xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="m:access-group-label" as="xs:string">
    <xsl:param name="name" as="xs:string"/>
    <xsl:sequence select="
      if ($name = 'persname') then 'Names &#8212; Persons'
      else if ($name = 'famname') then 'Names &#8212; Families'
      else if ($name = 'corpname') then 'Names &#8212; Corporate Bodies'
      else if ($name = 'subject') then 'Subjects'
      else if ($name = 'geogname') then 'Places'
      else if ($name = 'genreform') then 'Genres / Forms'
      else if ($name = 'occupation') then 'Occupations'
      else m:capitalize($name)
    "/>
  </xsl:function>

  <!-- ===== Document assembly ===== -->

  <xsl:template name="m:render-pdf">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:param name="status" as="xs:string"/>

    <xsl:variable name="title" select="m:record-title($record)" as="xs:string"/>
    <xsl:variable name="label" select="m:status-label($status)" as="xs:string"/>
    <xsl:variable name="callno" select="m:call-number($record)" as="xs:string"/>
    <xsl:variable name="repo" select="m:repository-display($record)" as="xs:string"/>
    <xsl:variable name="notes" select="$record/car:resource/car:note" as="element(car:note)*"/>
    <xsl:variable name="components" select="$record/car:resource/car:component" as="element(car:component)*"/>
    <xsl:variable name="access" select="$record/car:resource/car:controlaccess/*" as="element()*"/>

    <xsl:variable name="overview-present" select="
      $repo != '' or $callno != '' or exists(m:creators($record))
      or exists($record/car:resource/car:date) or exists($record/car:resource/car:extent)
      or exists($record/car:resource/car:language) or exists($notes[@type = 'abstract'])" as="xs:boolean"/>
    <xsl:variable name="admin-notes" select="$notes[@type = ('accessrestrict', 'userestrict', 'acqinfo', 'prefercite', 'processinfo')]" as="element(car:note)*"/>
    <xsl:variable name="narrative-order" select="('bioghist', 'scopecontent', 'arrangement', 'phystech', 'odd')" as="xs:string*"/>

    <!-- Single source of truth for both the bookmark tree and the TOC. Only
         sections that actually render are listed. -->
    <xsl:variable name="toc" as="element(m:entry)*">
      <xsl:if test="$overview-present"><m:entry id="sec-overview" label="Collection Overview"/></xsl:if>
      <xsl:if test="exists($admin-notes)"><m:entry id="sec-admin" label="Administrative Information"/></xsl:if>
      <xsl:for-each select="$narrative-order">
        <xsl:variable name="t" select="." as="xs:string"/>
        <xsl:if test="exists($notes[@type = $t])">
          <m:entry id="sec-{$t}" label="{m:section-title($notes[@type = $t][1])}"/>
        </xsl:if>
      </xsl:for-each>
      <xsl:if test="exists($components)"><m:entry id="sec-contents" label="Collection Contents"/></xsl:if>
      <xsl:if test="exists($access)"><m:entry id="sec-search" label="Selected Search Terms"/></xsl:if>
    </xsl:variable>

    <fo:root>
      <fo:layout-master-set>
        <fo:simple-page-master master-name="title" page-height="11in" page-width="8.5in"
            margin-top="0.4in" margin-bottom="0.4in" margin-left="0.7in" margin-right="0.7in">
          <fo:region-body margin-bottom="0.3in"/>
          <fo:region-after extent="0.3in"/>
        </fo:simple-page-master>
        <fo:simple-page-master master-name="content" page-height="11in" page-width="8.5in"
            margin-top="0.4in" margin-bottom="0.4in" margin-left="0.7in" margin-right="0.7in">
          <fo:region-body margin-top="0.6in" margin-bottom="0.3in"/>
          <fo:region-before extent="0.55in"/>
          <fo:region-after extent="0.3in"/>
        </fo:simple-page-master>
      </fo:layout-master-set>

      <fo:bookmark-tree>
        <fo:bookmark internal-destination="title-page"><fo:bookmark-title>Title Page</fo:bookmark-title></fo:bookmark>
        <fo:bookmark internal-destination="toc"><fo:bookmark-title>Table of Contents</fo:bookmark-title></fo:bookmark>
        <xsl:for-each select="$toc">
          <fo:bookmark internal-destination="{@id}">
            <fo:bookmark-title><xsl:value-of select="@label"/></fo:bookmark-title>
            <xsl:if test="@id = 'sec-contents'">
              <xsl:for-each select="$components">
                <fo:bookmark internal-destination="contents-{position()}">
                  <fo:bookmark-title><xsl:value-of select="m:contents-heading(., position())" separator=""/></fo:bookmark-title>
                </fo:bookmark>
              </xsl:for-each>
            </xsl:if>
          </fo:bookmark>
        </xsl:for-each>
      </fo:bookmark-tree>

      <fo:page-sequence master-reference="title" initial-page-number="1" force-page-count="no-force">
        <fo:static-content flow-name="xsl-region-after" role="artifact">
          <fo:block text-align="center" font-family="{$sans}" font-size="9pt" color="{$muted}"
              padding-top="8pt"><xsl:value-of select="$label"/></fo:block>
        </fo:static-content>
        <fo:flow flow-name="xsl-region-body" font-family="{$sans}" color="{$ink}">
          <fo:block id="title-page" text-align="center" font-size="10pt">Yale University Library</fo:block>
          <xsl:if test="$repo != ''">
            <fo:block text-align="center" font-size="10pt"><xsl:value-of select="$repo"/></fo:block>
          </xsl:if>
          <fo:block text-align="center" font-size="22pt" font-weight="bold" line-height="1.15"
              space-before="1.35in" space-after="12pt" keep-with-next.within-page="always">
            <xsl:value-of select="concat('Guide to the ', $title)"/>
          </fo:block>
          <xsl:if test="$callno != ''">
            <fo:block text-align="center" font-family="{$serif}" font-size="17pt" font-weight="bold">
              <xsl:value-of select="$callno"/>
            </fo:block>
          </xsl:if>
            <xsl:if test="m:repository-entry($record)?short = 'BRBL'">
              <fo:block text-align="center" space-before="0.75in" space-after="10pt">
                <fo:external-graphic src="url('{$m:beinecke-image}')" content-width="186pt"
                    content-height="scale-to-fit" role="artifact"/>
              </fo:block>
            </xsl:if>
          <xsl:if test="exists(m:creators($record))">
            <fo:block text-align="center" font-size="10pt" space-before="4pt">
              <xsl:value-of select="string-join(m:creators($record), '; ')"/>
            </fo:block>
          </xsl:if>
          <xsl:if test="m:resource-dates($record) != ''">
            <fo:block text-align="center" font-size="10pt" space-before="7pt">
              <xsl:value-of select="m:resource-dates($record)"/>
            </fo:block>
          </xsl:if>
          <xsl:if test="$record/car:provenance/car:source/@kind = 'native-importer-csv'">
            <fo:block text-align="center" font-size="9pt" color="{$muted}" space-before="7pt">Component spreadsheet</fo:block>
          </xsl:if>
        </fo:flow>
      </fo:page-sequence>

      <fo:page-sequence master-reference="content" initial-page-number="auto" force-page-count="no-force">
        <fo:static-content flow-name="xsl-region-before" role="artifact">
          <fo:table table-layout="fixed" width="100%" font-family="{$sans}" font-size="8.5pt" line-height="11pt" color="{$ink}">
            <fo:table-column column-width="proportional-column-width(2)"/>
            <fo:table-column column-width="proportional-column-width(3)"/>
            <fo:table-body>
              <fo:table-row>
                <fo:table-cell padding-right="7pt">
                  <fo:block><fo:retrieve-marker retrieve-class-name="series" retrieve-position="first-including-carryover"
                      retrieve-boundary="page-sequence"/></fo:block>
                  <xsl:if test="$label = 'Review Only'"><fo:block><xsl:value-of select="$label"/></fo:block></xsl:if>
                </fo:table-cell>
                <fo:table-cell text-align="right">
                  <fo:block><xsl:value-of select="m:running-title($title)"/></fo:block>
                  <xsl:if test="$callno != '' and $callno != $title"><fo:block><xsl:value-of select="m:running-title($callno)"/></fo:block></xsl:if>
                </fo:table-cell>
              </fo:table-row>
            </fo:table-body>
          </fo:table>
        </fo:static-content>
        <fo:static-content flow-name="xsl-region-after" role="artifact">
          <fo:block font-family="{$sans}" font-size="8.5pt" color="{$ink}" text-align="center" padding-top="8pt">
            Page <fo:page-number/> of <fo:page-number-citation-last ref-id="doc-end"/>
          </fo:block>
        </fo:static-content>

        <fo:flow flow-name="xsl-region-body" font-family="{$sans}" font-size="10.5pt" line-height="13pt" color="{$ink}">

          <!-- Table of contents -->
          <xsl:call-template name="m:heading">
            <xsl:with-param name="id" select="'toc'"/>
            <xsl:with-param name="text" select="'Table of Contents'"/>
          </xsl:call-template>
          <xsl:for-each select="$toc">
            <fo:block text-align-last="justify" start-indent="0.15in" space-after="1pt" font-family="{$serif}" font-size="10pt">
              <fo:basic-link internal-destination="{@id}" color="{$ink}"><xsl:value-of select="@label"/></fo:basic-link>
              <fo:leader leader-pattern="dots" leader-length.minimum="12pt" leader-length.optimum="40pt" leader-length.maximum="100%"/>
              <fo:basic-link internal-destination="{@id}" color="{$muted}"><fo:page-number-citation ref-id="{@id}"/></fo:basic-link>
            </fo:block>
            <xsl:if test="@id = 'sec-contents'">
              <xsl:for-each select="$components[string(@level) = 'series']">
                <fo:block text-align-last="justify" space-after="2pt" start-indent="0.25in"
                    font-family="{$serif}" font-size="10pt" color="{$ink}">
                  <xsl:variable name="heading-link" as="element(fo:basic-link)">
                    <fo:basic-link internal-destination="contents-{position()}" color="{$muted}">
                      <xsl:sequence select="m:contents-heading(., position())"/>
                    </fo:basic-link>
                  </xsl:variable>
                  <xsl:sequence select="m:preserve-heading-spacing($heading-link)"/>
                  <fo:leader leader-pattern="dots" leader-length.minimum="12pt" leader-length.optimum="40pt" leader-length.maximum="100%"/>
                  <fo:basic-link internal-destination="contents-{position()}" color="{$muted}"><fo:page-number-citation ref-id="contents-{position()}"/></fo:basic-link>
                </fo:block>
              </xsl:for-each>
            </xsl:if>
          </xsl:for-each>

          <xsl:if test="exists($toc)"><fo:block break-after="page"/></xsl:if>

          <!-- Collection overview -->
          <xsl:if test="$overview-present">
            <xsl:call-template name="m:heading">
              <xsl:with-param name="id" select="'sec-overview'"/>
              <xsl:with-param name="text" select="'Collection Overview'"/>
            </xsl:call-template>
            <fo:table table-layout="fixed" width="100%" space-after="6pt">
              <fo:table-column column-width="1.95in"/>
              <fo:table-column column-width="proportional-column-width(1)"/>
              <fo:table-body>
                <xsl:call-template name="m:overview-row"><xsl:with-param name="label" select="'Repository'"/><xsl:with-param name="value" select="$repo"/></xsl:call-template>
                <xsl:call-template name="m:overview-row"><xsl:with-param name="label" select="'Call Number'"/><xsl:with-param name="value" select="$callno"/></xsl:call-template>
                <xsl:call-template name="m:overview-row"><xsl:with-param name="label" select="'Creator'"/><xsl:with-param name="value" select="string-join(m:creators($record), '; ')"/></xsl:call-template>
                <xsl:call-template name="m:overview-row"><xsl:with-param name="label" select="'Title'"/><xsl:with-param name="value" select="$title"/></xsl:call-template>
                <xsl:call-template name="m:overview-row"><xsl:with-param name="label" select="'Dates'"/><xsl:with-param name="value" select="m:resource-dates($record)"/></xsl:call-template>
                <xsl:call-template name="m:overview-row"><xsl:with-param name="label" select="'Extent'"/><xsl:with-param name="value" select="string-join($record/car:resource/car:extent/car:display ! m:display-extent(string(.)), '; ')"/></xsl:call-template>
                <xsl:call-template name="m:overview-row"><xsl:with-param name="label" select="'Language'"/><xsl:with-param name="value" select="normalize-space(string-join($record/car:resource/car:language ! normalize-space(string(.)), '; '))"/></xsl:call-template>
                <xsl:call-template name="m:overview-row"><xsl:with-param name="label" select="'Summary'"/><xsl:with-param name="value" select="string-join($notes[@type = 'abstract']/car:p ! normalize-space(string(.)), ' ')"/></xsl:call-template>
              </fo:table-body>
            </fo:table>
          </xsl:if>

          <!-- Administrative information -->
          <xsl:if test="exists($admin-notes)">
            <xsl:call-template name="m:heading">
              <xsl:with-param name="id" select="'sec-admin'"/>
              <xsl:with-param name="text" select="'Administrative Information'"/>
            </xsl:call-template>
            <xsl:for-each select="$admin-notes">
              <fo:block font-family="{$sans}" font-size="10.5pt" font-weight="bold" color="{$ink}"
                  space-before="8pt" space-after="3pt" keep-with-next.within-page="always"><xsl:value-of select="m:section-title(.)"/></fo:block>
              <xsl:for-each select="car:p">
                <fo:block space-after="5pt"><xsl:value-of select="normalize-space(string(.))"/></fo:block>
              </xsl:for-each>
            </xsl:for-each>
          </xsl:if>

          <!-- Narrative sections -->
          <xsl:for-each select="$narrative-order">
            <xsl:variable name="t" select="." as="xs:string"/>
            <xsl:for-each select="$notes[@type = $t]">
              <xsl:if test="position() = 1">
                <xsl:call-template name="m:heading">
                  <xsl:with-param name="id" select="concat('sec-', $t)"/>
                  <xsl:with-param name="text" select="m:section-title(.)"/>
                </xsl:call-template>
              </xsl:if>
              <xsl:for-each select="car:p">
                <fo:block space-after="6pt">
                  <xsl:if test="$t = 'arrangement'"><xsl:attribute name="font-style">italic</xsl:attribute></xsl:if>
                  <xsl:value-of select="normalize-space(string(.))"/>
                </fo:block>
              </xsl:for-each>
            </xsl:for-each>
          </xsl:for-each>

          <!-- Collection contents -->
          <xsl:if test="exists($components)">
            <xsl:call-template name="m:heading">
              <xsl:with-param name="id" select="'sec-contents'"/>
              <xsl:with-param name="text" select="'Collection Contents'"/>
              <xsl:with-param name="break-before" select="if ($toc[1]/@id != 'sec-contents') then 'page' else 'auto'"/>
            </xsl:call-template>
            <fo:table table-layout="fixed" width="100%">
              <fo:table-column column-width="1.1in"/>
              <fo:table-column column-width="proportional-column-width(1)"/>
              <fo:table-column column-width="1.2in"/>
              <fo:table-header>
                <fo:table-row border-bottom="0.5pt solid {$rule}">
                  <fo:table-cell padding-bottom="3pt">
                    <fo:block font-family="{$serif}" font-size="10pt" font-weight="bold">Container</fo:block>
                  </fo:table-cell>
                  <fo:table-cell padding-bottom="3pt">
                    <fo:block font-family="{$serif}" font-size="10pt" font-weight="bold">Description</fo:block>
                  </fo:table-cell>
                  <fo:table-cell padding-bottom="3pt" padding-left="5pt">
                    <fo:block font-family="{$serif}" font-size="10pt" font-weight="bold">Date</fo:block>
                  </fo:table-cell>
                </fo:table-row>
              </fo:table-header>
              <fo:table-body>
                <xsl:for-each select="$components">
                  <xsl:call-template name="m:contents-rows">
                    <xsl:with-param name="component" select="."/>
                    <xsl:with-param name="depth" select="1"/>
                    <xsl:with-param name="ordinal" select="position()"/>
                    <xsl:with-param name="anchor" select="concat('contents-', position())"/>
                  </xsl:call-template>
                </xsl:for-each>
              </fo:table-body>
            </fo:table>
          </xsl:if>

          <!-- Selected search terms -->
          <xsl:if test="exists($access)">
            <xsl:call-template name="m:heading">
              <xsl:with-param name="id" select="'sec-search'"/>
              <xsl:with-param name="text" select="'Selected Search Terms'"/>
              <xsl:with-param name="break-before" select="if ($toc[1]/@id != 'sec-search') then 'page' else 'auto'"/>
            </xsl:call-template>
            <xsl:for-each-group select="$access" group-by="local-name(.)">
              <xsl:sort select="index-of(('persname', 'famname', 'corpname', 'subject', 'geogname', 'genreform', 'occupation'), current-grouping-key())"/>
              <fo:block font-family="{$sans}" font-size="10.5pt" font-weight="bold" color="{$ink}"
                  space-before="8pt" space-after="3pt" keep-with-next.within-page="always"><xsl:value-of select="m:access-group-label(current-grouping-key())"/></fo:block>
              <xsl:for-each select="current-group()">
                <fo:block start-indent="0.2in" space-after="2pt" font-size="10.5pt"><xsl:value-of select="normalize-space(string(.))"/></fo:block>
              </xsl:for-each>
            </xsl:for-each-group>
          </xsl:if>

          <fo:block id="doc-end"/>
        </fo:flow>
      </fo:page-sequence>
    </fo:root>
  </xsl:template>

  <xsl:function name="m:running-title" as="xs:string">
    <xsl:param name="text" as="xs:string"/>
    <xsl:sequence select="if (string-length($text) gt 72) then substring($text, 1, 69) || '…' else $text"/>
  </xsl:function>

  <xsl:template name="m:heading">
    <xsl:param name="id" as="xs:string"/>
    <xsl:param name="text" as="xs:string"/>
    <xsl:param name="break-before" as="xs:string" select="'auto'"/>
    <fo:block id="{$id}" font-family="{$serif}" font-size="14pt" font-weight="bold"
        border-top="0.75pt solid {$rule}" padding-top="3pt" space-before="16pt" space-after="8pt"
        break-before="{$break-before}" keep-with-next.within-page="always">
      <xsl:if test="$id = 'sec-search'">
        <fo:marker marker-class-name="series"><xsl:text>&#160;</xsl:text></fo:marker>
      </xsl:if>
      <xsl:value-of select="$text"/>
    </fo:block>
  </xsl:template>

  <xsl:template name="m:overview-row">
    <xsl:param name="label" as="xs:string"/>
    <xsl:param name="value" as="xs:string"/>
    <xsl:if test="normalize-space($value) != ''">
      <fo:table-row>
        <fo:table-cell padding-top="2pt" padding-bottom="2pt" padding-right="10pt">
          <fo:block font-size="10pt" font-weight="bold" text-align="right"><xsl:value-of select="upper-case($label) || ':'"/></fo:block>
        </fo:table-cell>
        <fo:table-cell padding-top="2pt" padding-bottom="2pt">
          <fo:block font-size="10.5pt"><xsl:value-of select="$value"/></fo:block>
        </fo:table-cell>
      </fo:table-row>
    </xsl:if>
  </xsl:template>

  <!-- One contents row per component, recursing into children. Series and
       subseries render as headings with no container cell; files and items
       render with their box/folder (or barcode) summary in the container
       column so locations stay scannable. Indentation tracks nesting depth. -->
  <xsl:template name="m:contents-rows">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:param name="depth" as="xs:integer"/>
    <xsl:param name="ordinal" as="xs:integer" select="0"/>
    <xsl:param name="anchor" as="xs:string" select="''"/>
    <xsl:variable name="level" select="string($component/@level)" as="xs:string"/>
    <xsl:variable name="heading" select="$level = ('series', 'subseries')" as="xs:boolean"/>
    <xsl:variable name="containers" select="m:component-container-summary($component)" as="xs:string"/>
    <xsl:variable name="dates" select="string-join(m:component-dates($component)[. != ''], ', ')" as="xs:string"/>
    <xsl:variable name="extent" select="m:component-extent($component)" as="xs:string"/>
    <xsl:variable name="note-text" select="m:component-note-text($component)" as="xs:string"/>
    <xsl:variable name="flags" select="m:component-flags($component)" as="xs:string"/>
    <xsl:variable name="meta" select="string-join((if ($heading) then $dates else '', $extent)[. != ''], ' &#183; ')" as="xs:string"/>
    <xsl:variable name="indent" select="concat(($depth - 1) * 0.2, 'in')" as="xs:string"/>
    <fo:table-row keep-together.within-page="auto" border-bottom="0.35pt solid {$line}">
      <xsl:if test="not($heading)">
        <fo:table-cell padding-top="1.5pt" padding-bottom="1.5pt" padding-right="8pt">
          <fo:block font-size="9pt" color="{$muted}"><xsl:value-of select="$containers"/></fo:block>
        </fo:table-cell>
      </xsl:if>
      <fo:table-cell number-columns-spanned="{if ($heading) then 3 else 1}"
          padding-top="{if ($heading) then '10pt' else '1.5pt'}" padding-bottom="1.5pt">
        <xsl:if test="$level = 'series'">
          <fo:block font-size="0pt" line-height="0pt">
            <fo:marker marker-class-name="series">
              <xsl:value-of select="m:running-title(string-join(m:contents-heading($component, $ordinal) ! string(.), ''))"/>
            </fo:marker>
            <xsl:text>&#160;</xsl:text>
          </fo:block>
        </xsl:if>
        <xsl:variable name="heading-block" as="element(fo:block)">
          <fo:block start-indent="{$indent}"
              font-family="{if ($heading) then $serif else $sans}"
              font-size="{if ($level = 'series') then '12pt' else if ($level = 'subseries') then '11pt' else '10pt'}"
              font-weight="{if ($heading) then 'bold' else 'normal'}"
              color="{$ink}">
            <xsl:if test="$anchor != ''"><xsl:attribute name="id" select="$anchor"/></xsl:if>
            <xsl:sequence select="m:contents-heading($component, $ordinal)"/>
            <xsl:if test="$meta != ''">
              <fo:inline font-family="{$sans}" font-size="8.5pt" color="{$muted}"><xsl:text>&#160;&#160;</xsl:text><xsl:value-of select="$meta"/></fo:inline>
            </xsl:if>
            <xsl:if test="$flags != ''">
              <fo:inline font-family="{$sans}" font-size="8pt" color="{$ink}" font-weight="bold"><xsl:text>&#160;&#160;</xsl:text><xsl:value-of select="$flags"/></fo:inline>
            </xsl:if>
          </fo:block>
        </xsl:variable>
        <xsl:sequence select="m:preserve-heading-spacing($heading-block)"/>
        <xsl:if test="$note-text != ''">
          <fo:block start-indent="{$indent}" font-size="9.5pt" color="{$ink}" space-after="1pt"><xsl:value-of select="$note-text"/></fo:block>
        </xsl:if>
      </fo:table-cell>
      <xsl:if test="not($heading)">
        <fo:table-cell padding-top="1.5pt" padding-bottom="1.5pt" padding-left="5pt">
          <fo:block font-size="9pt" color="{$muted}"><xsl:value-of select="$dates"/></fo:block>
        </fo:table-cell>
      </xsl:if>
    </fo:table-row>
    <xsl:for-each select="$component/car:component">
      <xsl:call-template name="m:contents-rows">
        <xsl:with-param name="component" select="."/>
        <xsl:with-param name="depth" select="$depth + 1"/>
      </xsl:call-template>
    </xsl:for-each>
  </xsl:template>
</xsl:stylesheet>
