<?xml version="1.0" encoding="UTF-8"?>
<!-- Project a canonical CSV record to unpublished ArchivesSpace import EAD2002. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs car m">

  <xsl:function name="m:import-marker" as="processing-instruction()?">
    <xsl:param name="field" as="xs:string"/>
    <xsl:param name="value" as="xs:string?"/>
    <xsl:param name="generated" as="xs:boolean"/>
    <xsl:if test="$generated">
      <xsl:processing-instruction name="workbench-default" select="$field || ' ' || encode-for-uri($value)"/>
    </xsl:if>
  </xsl:function>

  <xsl:function name="m:ead2002-extent-text" as="xs:string">
    <xsl:param name="extent" as="element(car:extent)"/>
    <xsl:sequence select="if ($extent/car:quantity and $extent/car:unit) then concat($extent/car:quantity, ' ', $extent/car:unit) else string($extent/car:display)"/>
  </xsl:function>

  <xsl:template name="m:canonical-to-ead2002">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:param name="missing" as="xs:string*"/>
    <xsl:variable name="resource" select="$record/car:resource"/>
    <xsl:variable name="call" select="$resource/car:identifier[@kind = 'local'][1]"/>
    <xsl:variable name="guide" select="$resource/car:finding-aid"/>
    <ead xmlns="urn:isbn:1-931666-22-9" xmlns:xlink="http://www.w3.org/1999/xlink" audience="internal">
      <!-- Import values remain in the EAD. Record their origin on the affected nodes
           so a cataloging export can also recognize later edits and explicit values. -->
      <xsl:processing-instruction name="workbench-import">1</xsl:processing-instruction>
      <eadheader>
        <eadid>
          <xsl:value-of select="($guide/@ead-id[normalize-space()], $call)[1]"/>
          <xsl:sequence select="m:import-marker('ead_id', $call, not(normalize-space($guide/@ead-id)))"/>
        </eadid>
        <filedesc>
          <titlestmt>
            <titleproper><xsl:apply-templates select="$record/car:resource/car:title[@kind = 'primary'][1]/node()" mode="m:ead2002-inline"/></titleproper>
          </titlestmt>
        </filedesc>
        <xsl:if test="$guide">
          <profiledesc><langusage><language>
            <xsl:if test="$guide/@language"><xsl:attribute name="langcode" select="$guide/@language"/></xsl:if>
            <xsl:if test="$guide/@script"><xsl:attribute name="scriptcode" select="$guide/@script"/></xsl:if>
            <xsl:value-of select="$guide/@language"/>
            <xsl:sequence select="m:import-marker('fa_language', $guide/@language, 'fa_language' = $missing),
                                  m:import-marker('fa_script', $guide/@script, 'fa_script' = $missing)"/>
          </language></langusage></profiledesc>
        </xsl:if>
      </eadheader>
      <archdesc level="collection" audience="internal">
        <did>
          <unitid>
            <xsl:value-of select="$call"/>
            <xsl:sequence select="m:import-marker('call_number', $call, 'call_number' = $missing)"/>
          </unitid>
          <xsl:apply-templates select="$resource/car:repository" mode="m:ead2002-repository"/>
          <xsl:apply-templates select="$resource/car:origination" mode="m:ead2002-origination"/>
          <unittitle>
            <xsl:variable name="title" select="$resource/car:title[@kind='primary'][1]"/>
            <xsl:apply-templates select="$title/node()" mode="m:ead2002-inline"/>
            <xsl:sequence select="m:import-marker('collection_name', $title, 'collection_name' = $missing)"/>
          </unittitle>
          <xsl:apply-templates select="$resource/car:date" mode="m:ead2002-date">
            <xsl:with-param name="default" select="'col_date_expr' = $missing"/>
          </xsl:apply-templates>
          <xsl:apply-templates select="$resource/car:language" mode="m:ead2002-language">
            <xsl:with-param name="default" select="'col_language' = $missing"/>
          </xsl:apply-templates>
          <xsl:for-each select="$resource/car:extent">
            <xsl:call-template name="m:ead2002-extent-content">
              <xsl:with-param name="extent" select="."/>
              <xsl:with-param name="default" select="position() = 1 and 'col_extent_no' = $missing"/>
            </xsl:call-template>
          </xsl:for-each>
          <xsl:for-each select="$resource/car:note[@type = 'abstract']">
            <abstract xmlns="urn:isbn:1-931666-22-9">
              <xsl:for-each select="car:p">
                <xsl:if test="position() gt 1"><lb/></xsl:if>
                <xsl:apply-templates select="node()" mode="m:ead2002-inline"/>
              </xsl:for-each>
            </abstract>
          </xsl:for-each>
          <xsl:apply-templates select="$resource/car:note[@type = 'physloc']" mode="m:ead2002-physloc"/>
        </did>
        <xsl:apply-templates select="$resource/car:note[not(@type = ('abstract', 'langmaterial', 'physloc'))]" mode="m:ead2002-note"/>
        <xsl:apply-templates select="$resource/car:controlaccess" mode="m:ead2002-controlaccess"/>
        <xsl:if test="$resource/car:component">
          <dsc>
            <xsl:apply-templates select="$resource/car:component" mode="m:ead2002-component"/>
          </dsc>
        </xsl:if>
      </archdesc>
    </ead>
  </xsl:template>

  <xsl:template match="car:component" mode="m:ead2002-component">
    <xsl:element name="c" namespace="urn:isbn:1-931666-22-9">
      <xsl:attribute name="level" select="@level"/>
      <xsl:if test="@otherlevel">
        <xsl:attribute name="otherlevel" select="@otherlevel"/>
      </xsl:if>
      <!-- ArchivesSpace generates a unique Ref ID when @id is absent. A row-N ID
           would collide with an existing Resource after a merge. -->
      <xsl:attribute name="audience" select="'internal'"/>
      <did xmlns="urn:isbn:1-931666-22-9">
        <xsl:if test="car:identifier[@kind = 'unitid'] != ''">
          <unitid><xsl:value-of select="normalize-space(car:identifier[@kind = 'unitid'][1])"/></unitid>
        </xsl:if>
        <xsl:apply-templates select="car:origination" mode="m:ead2002-origination"/>
        <unittitle><xsl:apply-templates select="car:title[@kind = 'primary'][1]/node()" mode="m:ead2002-inline"/></unittitle>
        <xsl:apply-templates select="car:date" mode="m:ead2002-date"/>
        <xsl:apply-templates select="car:container[not(@type='item_barcode')]" mode="m:ead2002-container"/>
        <xsl:apply-templates select="car:extent" mode="m:ead2002-extent"/>
        <xsl:apply-templates select="car:language" mode="m:ead2002-language"/>
        <xsl:apply-templates select="car:note[@type = 'physloc']" mode="m:ead2002-physloc"/>
      </did>
      <xsl:apply-templates select="car:note[not(@type = ('langmaterial', 'physloc'))]" mode="m:ead2002-note"/>
      <xsl:apply-templates select="car:controlaccess" mode="m:ead2002-controlaccess"/>
      <xsl:apply-templates select="car:component" mode="m:ead2002-component"/>
    </xsl:element>
  </xsl:template>

  <xsl:template match="car:repository" mode="m:ead2002-repository">
    <repository xmlns="urn:isbn:1-931666-22-9">
      <corpname><xsl:value-of select="."/></corpname>
    </repository>
  </xsl:template>

  <xsl:template match="car:origination" mode="m:ead2002-origination">
    <origination xmlns="urn:isbn:1-931666-22-9" label="{@kind}">
      <xsl:element name="{if (@name-type = 'corporate') then 'corpname' else if (@name-type = 'family') then 'famname' else 'persname'}">
        <xsl:call-template name="m:ead-name"/>
      </xsl:element>
    </origination>
  </xsl:template>

  <xsl:template match="car:date" mode="m:ead2002-date">
    <xsl:param name="default" as="xs:boolean" select="false()"/>
    <unitdate xmlns="urn:isbn:1-931666-22-9" type="{@type}">
      <xsl:if test="@normal">
        <xsl:attribute name="normal" select="@normal"/>
      </xsl:if>
      <xsl:value-of select="car:display"/>
      <xsl:sequence select="m:import-marker('col_date_expr', car:display, $default)"/>
    </unitdate>
  </xsl:template>

  <xsl:function name="m:container-id" as="xs:string">
    <xsl:param name="c" as="element(car:container)"/>
    <xsl:sequence select="'container-' || $c/../@source-row || '-' || (count($c/preceding-sibling::car:container)+1)"/>
  </xsl:function>
  <xsl:template match="car:container" mode="m:ead2002-container">
    <container xmlns="urn:isbn:1-931666-22-9" id="{m:container-id(.)}" type="{@type}">
      <xsl:if test="@kind='child'"><xsl:attribute name="parent" select="m:container-id(m:container-parent(.))"/></xsl:if>
      <xsl:value-of select="."/>
    </container>
  </xsl:template>

  <xsl:template match="car:extent" mode="m:ead2002-extent">
    <xsl:call-template name="m:ead2002-extent-content"><xsl:with-param name="extent" select="."/></xsl:call-template>
  </xsl:template>

  <xsl:template name="m:ead2002-extent-content">
    <xsl:param name="extent" as="element(car:extent)"/>
    <xsl:param name="default" as="xs:boolean" select="false()"/>
    <physdesc xmlns="urn:isbn:1-931666-22-9">
      <xsl:choose>
        <xsl:when test="$extent/@kind = 'unstructured'"><xsl:value-of select="$extent/car:display"/></xsl:when>
        <xsl:otherwise>
          <extent>
            <xsl:variable name="display" select="m:ead2002-extent-text($extent)"/>
            <xsl:value-of select="$display"/>
            <xsl:sequence select="m:import-marker('col_extent_no', $display, $default)"/>
          </extent>
        </xsl:otherwise>
      </xsl:choose>
    </physdesc>
  </xsl:template>

  <xsl:template match="car:language" mode="m:ead2002-language">
    <xsl:param name="default" as="xs:boolean" select="false()"/>
    <langmaterial xmlns="urn:isbn:1-931666-22-9">
      <language langcode="{@code}">
        <xsl:if test="@script"><xsl:attribute name="scriptcode" select="@script"/></xsl:if>
        <xsl:value-of select="."/>
        <xsl:sequence select="m:import-marker('col_language', @code, $default)"/>
      </language>
    </langmaterial>
  </xsl:template>

  <xsl:template match="car:note" mode="m:ead2002-note">
    <xsl:element name="{@type}" namespace="urn:isbn:1-931666-22-9">
      <xsl:attribute name="audience" select="'internal'"/>
      <xsl:for-each select="car:p">
        <p xmlns="urn:isbn:1-931666-22-9"><xsl:apply-templates select="node()" mode="m:ead2002-inline"/></p>
      </xsl:for-each>
    </xsl:element>
  </xsl:template>

  <xsl:template match="car:note[@type = 'physloc']" mode="m:ead2002-physloc">
    <physloc xmlns="urn:isbn:1-931666-22-9" audience="internal"><xsl:value-of select="string-join(car:p ! normalize-space(string(.)), ' ')"/></physloc>
  </xsl:template>

  <xsl:template match="text()" mode="m:ead2002-inline">
    <xsl:value-of select="."/>
  </xsl:template>

  <xsl:template match="car:inline" mode="m:ead2002-inline">
    <xsl:element name="{if (@type = 'title') then 'title' else 'emph'}" namespace="urn:isbn:1-931666-22-9">
      <xsl:if test="@render = ('bold', 'bolditalic', 'italic', 'underline', 'smcaps', 'sub', 'super', 'doublequote', 'singlequote', 'bolddoublequote', 'boldsinglequote', 'boldsmcaps', 'boldunderline', 'nonproport', 'altrender')">
        <xsl:attribute name="render" select="@render"/>
      </xsl:if>
      <xsl:apply-templates select="node()" mode="m:ead2002-inline"/>
    </xsl:element>
  </xsl:template>

  <xsl:template match="car:controlaccess" mode="m:ead2002-controlaccess">
    <controlaccess xmlns="urn:isbn:1-931666-22-9">
      <xsl:apply-templates select="*" mode="m:ead2002-access-point"/>
    </controlaccess>
  </xsl:template>

  <xsl:template match="car:controlaccess/*" mode="m:ead2002-access-point">
    <xsl:element name="{local-name()}" namespace="urn:isbn:1-931666-22-9">
      <xsl:call-template name="m:ead-name"/>
    </xsl:element>
  </xsl:template>
  <xsl:template name="m:ead-name">
    <xsl:if test="@authority"><xsl:attribute name="source" select="@authority"/></xsl:if>
    <xsl:copy-of select="@authfilenumber, @role"/>
    <xsl:value-of select="if (car:part) then string-join(car:part,' -- ') else ."/>
  </xsl:template>
</xsl:stylesheet>
