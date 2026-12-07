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

  <xsl:output method="xml" indent="yes" encoding="UTF-8"/>
  <xsl:strip-space elements="*"/>

  <xsl:variable name="ink" select="'#211d18'"/>
  <xsl:variable name="muted" select="'#8a8278'"/>
  <xsl:variable name="rule" select="'#c9bfa8'"/>
  <xsl:variable name="line" select="'#d9d2c4'"/>
  <xsl:variable name="brown" select="'#5a5247'"/>
  <xsl:variable name="stamp" select="'#9e2a2b'"/>
  <xsl:variable name="serif" select="'Times, serif'"/>
  <xsl:variable name="sans" select="'Helvetica, sans-serif'"/>
  <xsl:variable name="mono" select="'Courier, monospace'"/>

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

  <xsl:function name="m:contents-heading" as="xs:string">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:param name="ordinal" as="xs:integer"/>
    <xsl:variable name="level" select="string($component/@level)" as="xs:string"/>
    <xsl:variable name="unitid" select="m:component-unitid($component)" as="xs:string"/>
    <xsl:variable name="title" select="if (m:component-title($component) != '') then m:component-title($component) else '[untitled]'" as="xs:string"/>
    <xsl:sequence select="
      if ($level = 'series') then concat('Series ', (if ($unitid != '') then $unitid else string($ordinal)), '. ', $title)
      else if ($level = 'subseries' and $unitid != '') then concat('Subseries ', $unitid, '. ', $title)
      else $title
    "/>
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
            margin-top="0.9in" margin-bottom="0.9in" margin-left="0.9in" margin-right="0.9in">
          <fo:region-body/>
        </fo:simple-page-master>
        <fo:simple-page-master master-name="content" page-height="11in" page-width="8.5in"
            margin-top="0.85in" margin-bottom="0.85in" margin-left="0.9in" margin-right="0.9in">
          <fo:region-body margin-top="0.35in" margin-bottom="0.35in"/>
          <fo:region-before extent="0.3in"/>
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
                  <fo:bookmark-title><xsl:value-of select="m:contents-heading(., position())"/></fo:bookmark-title>
                </fo:bookmark>
              </xsl:for-each>
            </xsl:if>
          </fo:bookmark>
        </xsl:for-each>
      </fo:bookmark-tree>

      <!-- ===== Title page ===== -->
      <fo:page-sequence master-reference="title" force-page-count="no-force">
        <fo:flow flow-name="xsl-region-body" font-family="{$serif}" color="{$ink}">
          <fo:block-container id="title-page" height="9.2in" display-align="center">
            <fo:block text-align="center" font-family="{$sans}" font-size="13pt"
                letter-spacing="2pt" font-weight="bold" color="{$brown}" space-after="5pt">Yale Library</fo:block>
            <xsl:if test="$repo != ''">
              <fo:block text-align="center" font-family="{$sans}" font-size="10.5pt"
                  color="{$muted}" space-after="0.5in"><xsl:value-of select="$repo"/></fo:block>
            </xsl:if>
            <fo:block text-align="center" font-size="26pt" font-weight="bold"
                line-height="1.15" space-after="9pt"><xsl:value-of select="concat('Guide to the ', $title)"/></fo:block>
            <xsl:if test="$callno != ''">
              <fo:block text-align="center" font-family="{$mono}" font-size="12pt"
                  color="{$brown}" space-after="0.45in"><xsl:value-of select="$callno"/></fo:block>
            </xsl:if>
            <fo:block text-align="center" space-after="0.45in">
              <fo:external-graphic src="url('{$m:beinecke-image}')" content-width="186px" content-height="125px"/>
            </fo:block>
            <xsl:if test="exists(m:creators($record))">
              <fo:block text-align="center" font-size="11.5pt" space-after="4pt"><xsl:value-of select="string-join(m:creators($record), '; ')"/></fo:block>
            </xsl:if>
            <xsl:if test="m:resource-dates($record) != ''">
              <fo:block text-align="center" font-size="11pt" color="{$muted}" space-after="0.45in"><xsl:value-of select="m:resource-dates($record)"/></fo:block>
            </xsl:if>
            <fo:block text-align="center" font-family="{$sans}" font-weight="bold"
                font-size="12pt" letter-spacing="1.5pt" color="{$stamp}" text-transform="uppercase"><xsl:value-of select="$label"/></fo:block>
          </fo:block-container>
        </fo:flow>
      </fo:page-sequence>

      <!-- ===== Content ===== -->
      <fo:page-sequence master-reference="content" initial-page-number="1" force-page-count="no-force">
        <fo:static-content flow-name="xsl-region-before">
          <fo:block font-family="{$sans}" font-size="7.5pt" letter-spacing="1pt"
              color="{$muted}" text-align="center" text-transform="uppercase"><xsl:value-of select="$label"/></fo:block>
        </fo:static-content>
        <fo:static-content flow-name="xsl-region-after">
          <fo:block font-family="{$sans}" font-size="8pt" color="{$muted}"
              text-align-last="justify" border-top="0.5pt solid {$line}" padding-top="4pt">
            <fo:inline><xsl:value-of select="$title"/></fo:inline>
            <fo:leader leader-pattern="space" leader-length.optimum="100%"/>
            <fo:inline>Page <fo:page-number/> of <fo:page-number-citation-last ref-id="doc-end"/></fo:inline>
          </fo:block>
        </fo:static-content>

        <fo:flow flow-name="xsl-region-body" font-family="{$serif}" font-size="11pt" line-height="15pt" color="{$ink}">

          <!-- Table of contents -->
          <xsl:call-template name="m:heading">
            <xsl:with-param name="id" select="'toc'"/>
            <xsl:with-param name="text" select="'Table of Contents'"/>
          </xsl:call-template>
          <xsl:for-each select="$toc">
            <fo:block text-align-last="justify" space-after="3pt" font-family="{$sans}" font-size="10.5pt">
              <fo:basic-link internal-destination="{@id}" color="{$ink}"><xsl:value-of select="@label"/></fo:basic-link>
              <fo:leader leader-pattern="dots" leader-length.minimum="12pt" leader-length.optimum="40pt" leader-length.maximum="100%"/>
              <fo:basic-link internal-destination="{@id}" color="{$muted}"><fo:page-number-citation ref-id="{@id}"/></fo:basic-link>
            </fo:block>
            <xsl:if test="@id = 'sec-contents'">
              <xsl:for-each select="$components[string(@level) = 'series']">
                <fo:block text-align-last="justify" space-after="2pt" start-indent="0.25in"
                    font-family="{$sans}" font-size="9.5pt" color="{$muted}">
                  <fo:basic-link internal-destination="contents-{position()}" color="{$muted}"><xsl:value-of select="m:contents-heading(., position())"/></fo:basic-link>
                  <fo:leader leader-pattern="dots" leader-length.minimum="12pt" leader-length.optimum="40pt" leader-length.maximum="100%"/>
                  <fo:basic-link internal-destination="contents-{position()}" color="{$muted}"><fo:page-number-citation ref-id="contents-{position()}"/></fo:basic-link>
                </fo:block>
              </xsl:for-each>
            </xsl:if>
          </xsl:for-each>

          <!-- Collection overview -->
          <xsl:if test="$overview-present">
            <xsl:call-template name="m:heading">
              <xsl:with-param name="id" select="'sec-overview'"/>
              <xsl:with-param name="text" select="'Collection Overview'"/>
            </xsl:call-template>
            <fo:table table-layout="fixed" width="100%" space-after="6pt">
              <fo:table-column column-width="1.6in"/>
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
            </xsl:call-template>
            <fo:table table-layout="fixed" width="100%">
              <fo:table-column column-width="1.4in"/>
              <fo:table-column column-width="proportional-column-width(1)"/>
              <fo:table-header>
                <fo:table-row>
                  <fo:table-cell border-bottom="0.5pt solid {$rule}" padding-bottom="2pt">
                    <fo:block font-family="{$sans}" font-size="7.5pt" letter-spacing="0.5pt" color="{$muted}">CONTAINER</fo:block>
                  </fo:table-cell>
                  <fo:table-cell border-bottom="0.5pt solid {$rule}" padding-bottom="2pt">
                    <fo:block font-family="{$sans}" font-size="7.5pt" letter-spacing="0.5pt" color="{$muted}">DESCRIPTION</fo:block>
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

  <xsl:template name="m:heading">
    <xsl:param name="id" as="xs:string"/>
    <xsl:param name="text" as="xs:string"/>
    <fo:block id="{$id}" font-family="{$sans}" font-size="13pt" font-weight="bold"
        color="{$brown}" letter-spacing="0.5pt" border-bottom="1pt solid {$rule}"
        padding-bottom="3pt" space-before="22pt" space-after="10pt"
        keep-with-next.within-page="always"><xsl:value-of select="$text"/></fo:block>
  </xsl:template>

  <xsl:template name="m:overview-row">
    <xsl:param name="label" as="xs:string"/>
    <xsl:param name="value" as="xs:string"/>
    <xsl:if test="normalize-space($value) != ''">
      <fo:table-row>
        <fo:table-cell padding-top="2pt" padding-bottom="2pt" padding-right="10pt">
          <fo:block font-family="{$sans}" font-size="9pt" font-weight="bold" color="{$muted}"><xsl:value-of select="$label"/></fo:block>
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
    <xsl:variable name="heading-text" select="
      if ($heading) then m:contents-heading($component, $ordinal)
      else if (m:component-title($component) != '') then m:component-title($component)
      else '[untitled]'" as="xs:string"/>
    <xsl:variable name="meta" select="string-join(($dates, $extent)[. != ''], ' &#183; ')" as="xs:string"/>
    <xsl:variable name="indent" select="concat(($depth - 1) * 0.2, 'in')" as="xs:string"/>
    <fo:table-row keep-together.within-page="auto">
      <fo:table-cell padding-top="{if ($heading) then '10pt' else '1.5pt'}" padding-bottom="1.5pt" padding-right="8pt">
        <fo:block font-family="{$mono}" font-size="8.5pt" color="{$muted}">
          <xsl:value-of select="if (not($heading) and $containers != '') then $containers else '&#160;'"/>
        </fo:block>
      </fo:table-cell>
      <fo:table-cell padding-top="{if ($heading) then '10pt' else '1.5pt'}" padding-bottom="1.5pt">
        <fo:block start-indent="{$indent}"
            font-family="{if ($heading) then $sans else $serif}"
            font-size="{if ($level = 'series') then '12pt' else if ($level = 'subseries') then '11pt' else '10.5pt'}"
            font-weight="{if ($heading) then 'bold' else 'normal'}"
            color="{if ($heading) then $brown else $ink}">
          <xsl:if test="$anchor != ''"><xsl:attribute name="id" select="$anchor"/></xsl:if>
          <xsl:value-of select="$heading-text"/>
          <xsl:if test="$meta != ''">
            <fo:inline font-family="{$mono}" font-size="8.5pt" color="{$muted}"><xsl:text>&#160;&#160;</xsl:text><xsl:value-of select="$meta"/></fo:inline>
          </xsl:if>
          <xsl:if test="$flags != ''">
            <fo:inline font-family="{$sans}" font-size="8pt" color="{$stamp}" font-weight="bold"><xsl:text>&#160;&#160;</xsl:text><xsl:value-of select="$flags"/></fo:inline>
          </xsl:if>
        </fo:block>
        <xsl:if test="$note-text != ''">
          <fo:block start-indent="{$indent}" font-size="9.5pt" color="{$brown}" space-after="1pt"><xsl:value-of select="$note-text"/></fo:block>
        </xsl:if>
      </fo:table-cell>
    </fo:table-row>
    <xsl:for-each select="$component/car:component">
      <xsl:call-template name="m:contents-rows">
        <xsl:with-param name="component" select="."/>
        <xsl:with-param name="depth" select="$depth + 1"/>
      </xsl:call-template>
    </xsl:for-each>
  </xsl:template>
</xsl:stylesheet>
