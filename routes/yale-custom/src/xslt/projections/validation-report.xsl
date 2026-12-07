<?xml version='1.0' encoding='UTF-8'?>
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:m="urn:yale:bulk-import-workflow:local" xmlns:fo="http://www.w3.org/1999/XSL/Format" version="3.0" exclude-result-prefixes="xs m fo">
  <xsl:param name="output-base-uri" as="xs:string" select="''"/>
  <xsl:output name="m:report-html" method="html" html-version="5" encoding="UTF-8"/>
  <xsl:output name="m:report-xml" method="xml" indent="yes" encoding="UTF-8"/>
  <xsl:function name="m:artifact-uri" as="xs:string">
    <xsl:param name="source" as="xs:string"/>
    <xsl:param name="suffix" as="xs:string"/>
    <xsl:sequence select="if ($output-base-uri != '') then resolve-uri(concat(replace(tokenize(replace($source, '[?#].*$', ''), '/')[last()], '\.[^.]*$', ''), $suffix), $output-base-uri) else concat(replace(replace($source, '[?#].*$', ''), '\.[^./]*$', ''), $suffix)"/>
  </xsl:function>
  <xsl:template name="m:html-head">
    <xsl:param name="title" as="xs:string"/>
    <head>
      <meta charset="utf-8"/>
      <meta name="viewport" content="width=device-width, initial-scale=1"/>
      <title>
        <xsl:value-of select="$title"/>
      </title>
      <style>
        <xsl:value-of select="unparsed-text('../../assets/preview.css')"/>
      </style>
    </head>
  </xsl:template>
  <xsl:template name="m:report-header">
    <xsl:param name="report" as="element(validation-report)"/>
    <xsl:param name="title" as="xs:string" select="m:ui('report-title')"/>
    <header>
      <xsl:if test="$m:messages/@wording-status = 'owner-review'">
        <p class="review">
          <xsl:value-of select="m:ui('wording-review')"/>
        </p>
      </xsl:if>
      <h1>
        <xsl:value-of select="$title"/>
      </h1>
      <p class="source">
        <xsl:value-of select="m:ui('source')"/>
        <xsl:text> </xsl:text>
        <a href="{$report/@source}">
          <xsl:value-of select="$report/@source"/>
        </a>
      </p>
      <p class="status">
        <xsl:value-of select="m:ui(if (xs:integer($report/@errors) gt 0) then 'stopped' else if ($report/@format = 'ead-flattening') then 'flatten-ready' else 'ready')"/>
      </p>
      <div class="counts">
        <xsl:for-each select="('blocked', 'reported', 'fixed')">
          <span>
            <xsl:value-of select="m:ui(.)"/>
            <xsl:text> </xsl:text>
            <xsl:value-of select="if (. = 'blocked') then $report/@errors else if (. = 'reported') then $report/@warnings else $report/@fixed"/>
          </span>
        </xsl:for-each>
      </div>
    </header>
  </xsl:template>
  <xsl:template name="m:issue-location">
    <xsl:param name="issue" as="element(issue)"/>
    <xsl:param name="report" as="element(validation-report)"/>
    <p class="location">
      <xsl:if test="$issue/@row">
        <xsl:value-of select="m:ui(if ($report/@format = 'yale-custom-csv') then 'row' else 'component')"/>
        <xsl:text> </xsl:text>
        <xsl:value-of select="$issue/@row"/>
        <xsl:text> · </xsl:text>
      </xsl:if>
      <xsl:value-of select="$issue/@label"/>
    </p>
  </xsl:template>
  <xsl:template name="m:report-findings">
    <xsl:param name="report" as="element(validation-report)"/>
    <xsl:if test="$report/issue[@severity = ('error', 'warning')]">
      <section>
        <h2>
          <xsl:value-of select="m:ui('findings')"/>
        </h2>
        <ul class="findings">
          <xsl:for-each select="$report/issue[@severity = ('error', 'warning')]">
            <xsl:sort select="@severity"/>
            <li class="{@severity}">
              <xsl:call-template name="m:issue-location">
                <xsl:with-param name="issue" select="."/>
                <xsl:with-param name="report" select="$report"/>
              </xsl:call-template>
              <p>
                <span class="marker">
                  <xsl:value-of select="m:ui(if (@severity = 'error') then 'marker-blocked' else 'marker-reported')"/>
                </span>
                <xsl:value-of select="found"/>
              </p>
              <p>
                <xsl:value-of select="action"/>
              </p>
              <xsl:if test="choices"><details><summary><xsl:value-of select="m:ui('accepted-values')"/></summary><ul><xsl:for-each select="choices/choice"><li><xsl:value-of select="@label"/><xsl:text> (</xsl:text><xsl:value-of select="@code"/><xsl:text>)</xsl:text></li></xsl:for-each></ul></details></xsl:if>
            </li>
          </xsl:for-each>
        </ul>
      </section>
    </xsl:if>
    <xsl:if test="$report/issue[@severity = 'fixed']">
      <details>
        <summary>
          <xsl:value-of select="m:ui('changes')"/>
          <xsl:text> </xsl:text>
          <xsl:value-of select="$report/@fixed"/>
        </summary>
        <ul class="findings">
          <xsl:for-each select="$report/issue[@severity = 'fixed']">
            <li class="fixed">
              <xsl:call-template name="m:issue-location">
                <xsl:with-param name="issue" select="."/>
                <xsl:with-param name="report" select="$report"/>
              </xsl:call-template>
              <p>
                <span class="marker">
                  <xsl:value-of select="m:ui('marker-fixed')"/>
                </span>
                <xsl:value-of select="action"/>
              </p>
              <dl>
                <dt>
                  <xsl:value-of select="m:ui('before')"/>
                </dt>
                <dd>
                  <pre>
                    <xsl:value-of select="before"/>
                  </pre>
                </dd>
                <dt>
                  <xsl:value-of select="m:ui('after')"/>
                </dt>
                <dd>
                  <pre>
                    <xsl:value-of select="after"/>
                  </pre>
                </dd>
              </dl>
            </li>
          </xsl:for-each>
        </ul>
      </details>
    </xsl:if>
    <details>
      <summary>
        <xsl:value-of select="m:ui('checks')"/>
      </summary>
      <table>
        <tbody>
          <xsl:for-each select="$report/coverage/check[@layer != 'external'][not(@status = ('not-applicable', 'not-run'))]">
            <xsl:variable name="concept" select="string(@concept)"/>
            <tr>
              <th scope="row">
                <xsl:value-of select="$m:messages/concept[@key = $concept]/@label"/>
              </th>
              <td>
                <xsl:value-of select="m:ui(string(@status))"/>
              </td>
              <td>
                <xsl:value-of select="m:ui(concat('layer-', @layer))"/>
              </td>
            </tr>
          </xsl:for-each>
        </tbody>
      </table>
    </details>
  </xsl:template>
  <xsl:template name="m:render-report">
    <xsl:param name="report" as="element(validation-report)"/>
    <xsl:param name="ead-uri" as="xs:string" select="''"/>
    <html lang="en">
      <xsl:call-template name="m:html-head">
        <xsl:with-param name="title" select="m:ui('report-title')"/>
      </xsl:call-template>
      <body>
        <xsl:call-template name="m:report-header">
          <xsl:with-param name="report" select="$report"/>
        </xsl:call-template>
        <xsl:if test="$ead-uri != '' and xs:integer($report/@errors) = 0">
          <section>
            <a href="{$ead-uri}">
              <xsl:value-of select="m:ui('ead-link')"/>
            </a>
          </section>
        </xsl:if>
        <xsl:call-template name="m:report-findings">
          <xsl:with-param name="report" select="$report"/>
        </xsl:call-template>
      </body>
    </html>
  </xsl:template>
  <xsl:template name="m:save-report">
    <xsl:param name="report" as="element(validation-report)"/>
    <xsl:param name="xml" as="xs:boolean" select="true()"/>
    <xsl:param name="ead-uri" as="xs:string" select="''"/>
    <xsl:if test="$xml">
      <xsl:result-document href="{m:artifact-uri(string($report/@source), '-validation.xml')}" format="m:report-xml">
        <xsl:sequence select="$report"/>
      </xsl:result-document>
    </xsl:if>
    <xsl:result-document href="{m:artifact-uri(string($report/@source), '-validation.html')}" format="m:report-html">
      <xsl:call-template name="m:render-report">
        <xsl:with-param name="report" select="$report"/>
        <xsl:with-param name="ead-uri" select="$ead-uri"/>
      </xsl:call-template>
    </xsl:result-document>
  </xsl:template>
  <xsl:template name="m:blocked-pdf">
    <xsl:param name="report" as="element(validation-report)"/>
    <fo:root>
      <fo:layout-master-set>
        <fo:simple-page-master master-name="report" page-height="11in" page-width="8.5in" margin="0.75in">
          <fo:region-body/>
        </fo:simple-page-master>
      </fo:layout-master-set>
      <fo:page-sequence master-reference="report">
        <fo:flow flow-name="xsl-region-body" font-family="{doc('../../config/pdf-fop.xconf')/*/*[local-name() = 'families']/@sans}" font-size="11pt" line-height="16pt">
          <fo:block font-size="18pt" space-after="14pt">
            <xsl:value-of select="m:ui('stopped')"/>
          </fo:block>
          <xsl:for-each select="$report/issue[@severity = 'error']">
            <fo:block font-weight="bold" space-before="10pt">
              <xsl:value-of select="m:ui('row')"/>
              <xsl:text> </xsl:text>
              <xsl:value-of select="@row"/>
              <xsl:text> </xsl:text>
              <xsl:value-of select="@label"/>
            </fo:block>
            <fo:block>
              <xsl:value-of select="found"/>
            </fo:block>
            <fo:block>
              <xsl:value-of select="action"/>
            </fo:block>
          </xsl:for-each>
        </fo:flow>
      </fo:page-sequence>
    </fo:root>
  </xsl:template>
</xsl:stylesheet>
