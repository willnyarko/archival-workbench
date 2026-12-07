<?xml version="1.0" encoding="UTF-8"?>
<!-- Generate MARCXML from native CSV or supported EAD. EAD can supply
     collection creators and access points absent from CSV input. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs car m">

  <xsl:include href="../reader/native-importer-csv-to-canonical.xsl"/>
  <xsl:include href="../reader/ead-to-canonical.xsl"/>
  <xsl:include href="../projections/canonical-to-marc21.xsl"/>

  <xsl:output method="xml" indent="yes" encoding="UTF-8"/>

  <xsl:param name="collection-id" as="xs:string" select="'TEMP'"/>
  <xsl:param name="collection-title" as="xs:string" select="'Collection Title'"/>
  <xsl:param name="source-name" as="xs:string" select="'native importer CSV'"/>
  <xsl:param name="transform-version" as="xs:string" select="'native-importer-csv-shared-0.1'"/>
  <xsl:param name="generated-at" as="xs:string" select="''"/>

  <!-- The selected Project-panel file is passed as input-uri by the scenario. -->
  <xsl:param name="input-uri" as="xs:string" select="''"/>

  <xsl:template match="/transform-input">
    <xsl:if test="normalize-space($input-uri) = ''">
      <xsl:message terminate="yes">No input file. Right-click a CSV or EAD file in the Project panel and run Generate MARCXML.</xsl:message>
    </xsl:if>
    <!-- Collection-level creators and access points from the EAD reader go into MARC. -->
    <xsl:choose>
      <xsl:when test="m:is-ead-kind(m:detect-source-kind($input-uri, 'native-importer-csv'))">
        <xsl:variable name="from-ead" as="element(car:record)">
          <xsl:call-template name="m:ead-to-canonical">
            <xsl:with-param name="ead-root" select="doc($input-uri)/*"/>
            <xsl:with-param name="source-name" select="$input-uri"/>
            <xsl:with-param name="generated-at" select="$generated-at"/>
          </xsl:call-template>
        </xsl:variable>
        <xsl:call-template name="m:canonical-to-marc21">
          <xsl:with-param name="record" select="$from-ead"/>
        </xsl:call-template>
      </xsl:when>
      <xsl:otherwise>
      <!-- A document node, not a bare element: the templates below match at the root. -->
      <xsl:variable name="driver" as="document-node()">
        <xsl:document>
          <native-importer-csv href="{$input-uri}"/>
        </xsl:document>
      </xsl:variable>
      <xsl:apply-templates select="$driver"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <xsl:template match="/native-importer-csv">
    <xsl:variable name="record" as="element(car:record)">
      <xsl:call-template name="m:native-importer-csv-to-canonical">
        <xsl:with-param name="driver" select="."/>
        <xsl:with-param name="for-marc" select="true()"/>
        <xsl:with-param name="collection-id" select="$collection-id"/>
        <xsl:with-param name="collection-title" select="$collection-title"/>
        <xsl:with-param name="source-name" select="if ($source-name != 'native importer CSV') then $source-name else string(@href)"/>
        <xsl:with-param name="transform-version" select="$transform-version"/>
        <xsl:with-param name="generated-at" select="$generated-at"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:call-template name="m:canonical-to-marc21">
      <xsl:with-param name="record" select="$record"/>
    </xsl:call-template>
  </xsl:template>
</xsl:stylesheet>
