<?xml version="1.0" encoding="UTF-8"?>
<!-- Generate a PDF from native CSV, supported EAD, or a canonical
     record. Source detection can be overridden with source-kind. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:pjob="urn:yale:archival-pdf-job:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs car pjob m">

  <xsl:include href="../reader/native-importer-csv-to-canonical.xsl"/>
  <xsl:include href="../reader/ead-to-canonical.xsl"/>
  <xsl:include href="../projections/canonical-to-pdf.xsl"/>

  <xsl:param name="collection-id" as="xs:string" select="'TEMP'"/>
  <xsl:param name="collection-title" as="xs:string" select="'Collection Title'"/>
  <xsl:param name="source-name" as="xs:string" select="'unspecified source'"/>
  <xsl:param name="source-status" as="xs:string" select="'prepublication'"/>
  <xsl:param name="transform-version" as="xs:string" select="'native-importer-csv-shared-0.1'"/>
  <xsl:param name="generated-at" as="xs:string" select="''"/>

  <xsl:param name="input-uri" as="xs:string" select="''"/>
  <!-- Auto-detect native CSV or a registered EAD namespace unless overridden. -->
  <xsl:param name="source-kind" as="xs:string" select="''"/>

  <xsl:variable name="effective-source-kind" as="xs:string" select="
    if (normalize-space($source-kind) != '') then normalize-space($source-kind)
    else m:detect-source-kind($input-uri, 'native-importer-csv')"/>

  <xsl:template match="/transform-input">
    <xsl:if test="normalize-space($input-uri) = ''">
      <xsl:message terminate="yes">No input file. Select a native CSV or ArchivesSpace EAD export and run Generate PDF.</xsl:message>
    </xsl:if>
    <xsl:variable name="job" as="document-node()">
      <xsl:document>
        <pjob:pdf-job href="{$input-uri}" source-kind="{$effective-source-kind}" source-status="{$source-status}"/>
      </xsl:document>
    </xsl:variable>
    <xsl:apply-templates select="$job"/>
  </xsl:template>

  <xsl:template match="/pjob:pdf-job">
    <xsl:variable name="href" select="resolve-uri(string(@href), base-uri(.))" as="xs:string"/>
    <xsl:variable name="kind" select="lower-case(normalize-space(string(@source-kind)))" as="xs:string"/>
    <xsl:variable name="status" select="if (@source-status) then lower-case(normalize-space(string(@source-status))) else $source-status" as="xs:string"/>
    <xsl:variable name="record" as="element(car:record)">
      <xsl:choose>
        <xsl:when test="$kind = 'native-importer-csv'">
          <xsl:variable name="driver" as="element(native-importer-csv)">
            <native-importer-csv href="{$href}" collection-id="{$collection-id}" title="{$collection-title}"/>
          </xsl:variable>
          <xsl:call-template name="m:native-importer-csv-to-canonical">
            <xsl:with-param name="driver" select="$driver"/>
            <xsl:with-param name="collection-id" select="$collection-id"/>
            <xsl:with-param name="collection-title" select="$collection-title"/>
            <xsl:with-param name="source-name" select="string(@href)"/>
            <xsl:with-param name="transform-version" select="$transform-version"/>
            <xsl:with-param name="generated-at" select="$generated-at"/>
          </xsl:call-template>
        </xsl:when>
        <xsl:when test="m:is-ead-kind($kind)">
          <xsl:call-template name="m:ead-to-canonical">
            <xsl:with-param name="ead-root" select="doc($href)/*"/>
            <xsl:with-param name="source-name" select="string(@href)"/>
            <xsl:with-param name="generated-at" select="$generated-at"/>
          </xsl:call-template>
        </xsl:when>
        <xsl:when test="$kind = 'canonical'">
          <xsl:sequence select="doc($href)/car:record"/>
        </xsl:when>
        <xsl:otherwise>
          <xsl:message terminate="yes">Unsupported PDF source-kind. Supported values are native-importer-csv, ead2002, ead3, and canonical.</xsl:message>
        </xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:call-template name="m:render-pdf">
      <xsl:with-param name="record" select="$record"/>
      <xsl:with-param name="status" select="$status"/>
    </xsl:call-template>
  </xsl:template>


  <xsl:template match="/native-importer-csv">
    <xsl:variable name="record" as="element(car:record)">
      <xsl:call-template name="m:native-importer-csv-to-canonical">
        <xsl:with-param name="driver" select="."/>
        <xsl:with-param name="collection-id" select="$collection-id"/>
        <xsl:with-param name="collection-title" select="$collection-title"/>
        <xsl:with-param name="source-name" select="if ($source-name != 'unspecified source') then $source-name else string(@href)"/>
        <xsl:with-param name="transform-version" select="$transform-version"/>
        <xsl:with-param name="generated-at" select="$generated-at"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:call-template name="m:render-pdf">
      <xsl:with-param name="record" select="$record"/>
      <xsl:with-param name="status" select="$source-status"/>
    </xsl:call-template>
  </xsl:template>

  <xsl:template match="/car:record">
    <xsl:call-template name="m:render-pdf">
      <xsl:with-param name="record" select="."/>
      <xsl:with-param name="status" select="$source-status"/>
    </xsl:call-template>
  </xsl:template>

  <xsl:template match="/*[local-name() = 'ead']">
    <xsl:variable name="record" as="element(car:record)">
      <xsl:call-template name="m:ead-to-canonical">
        <xsl:with-param name="ead-root" select="."/>
        <xsl:with-param name="source-name" select="$source-name"/>
        <xsl:with-param name="generated-at" select="$generated-at"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:call-template name="m:render-pdf">
      <xsl:with-param name="record" select="$record"/>
      <xsl:with-param name="status" select="$source-status"/>
    </xsl:call-template>
  </xsl:template>
</xsl:stylesheet>
