function Show-AcmCertificate
{
    [CmdletBinding()]
    [Alias('acm_cert_show')]
    param (
        [Parameter(Position = 0)]
        [ValidateSet('Association', 'Expiry', 'General', 'Validation', 'X509')]
        [string]
        $View = 'General',

        [ValidateSet('InUse', 'Exportable', 'Renewable', 'Type', 'Status', $null)]
        [string]
        $GroupBy = 'Type',

        [Int[]]
        $Sort,

        [Int[]]
        $Exclude,

        [ScriptBlock]
        $Where = {$true},

        [switch]
        $PassThru,

        [switch]
        $PlainText,

        [switch]
        $NoRowSeparator
    )

    # Use snake_case.
    $_view             = $View
    $_group_by         = $GroupBy
    $_sort             = $Sort
    $_exclude          = $Exclude
    $_where            = $Where
    $_pass_thru        = $PassThru.IsPresent
    $_plain_text       = $PlainText.IsPresent
    $_no_row_separator = $NoRowSeparator.IsPresent

    # For easy pick-up later.
    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name
    $_dash        = $_plain_text ? '-' : "$($PSStyle.Dim)-$($PSStyle.Reset)"
    $_now         = Get-Date

    $_view_definition = @{
        Association = @(
            'CertificateId', 'DomainName', 'Type', 'AssociatedResource'
        )
        X509 = @(
            'CertificateId', 'Subject', 'Issuer', 'Serial', 'KeyAlgorithm', 'SignatureAlgorithm',
            'NotBefore', 'NotAfter'
        )
        Expiry = @(
            'CertificateId', 'DomainName', 'Type', 'Renewable',
            'IssuedAt', 'ImportedAt', 'NotBefore', 'NotAfter', 'DaysToExpiry'
        )
        General = @(
            'CertificateId', 'DomainName', 'SubjectAlternativeNames',
            'Type', 'InUse', 'Renewable', 'Exportable', 'Status', 'ExpiryDate'
        )
        Validation = @(
            'CertificateId', 'DomainName',
            'ValidationMethod', 'ValidationDomain', 'ValidationChallenge', 'ValidationStatus'
        )
    }

    $_select_definition = @{
        AssociatedResource = {
            $_all_association =
                @($_cert_detail_lookup[$_.CertificateArn].InUseBy) + @($_api_domain_lookup[$_.CertificateArn])
            $_all_association ?? $_dash
        }
        CertificateId = {
            $_.CertificateArn -split '/' | Select-Object -Last 1
        }
        DaysToExpiry = {
            $_days = ($_.NotAfter - $_now).Days
            New-NumberInfo $_days
        }
        DomainName = {
            $_.DomainName
        }
        ExpiryDate = {
            $_.NotAfter ?? $_dash
        }
        Exportable = {
            $_desc = $_.ExportOption
            New-Checkbox -PlainText:$_plain_text -Description $_desc ($_desc -eq 'ENABLED')
        }
        ImportedAt = {
            $_.ImportedAt ?? $_dash
        }
        InUse = {
            $_desc = $_.InUse ? 'Yes' : 'No'
            New-Checkbox -PlainText:$_plain_text -Description $_desc $_.InUse
        }
        IssuedAt = {
            $_.IssuedAt ?? $_dash
        }
        Issuer = {
            $_cert_detail_lookup[$_.CertificateArn].Issuer
        }
        KeyAlgorithm = {
            $_cert_detail_lookup[$_.CertificateArn].KeyAlgorithm
        }
        NotAfter = {
            $_.NotAfter ?? $_dash
        }
        NotBefore = {
            $_.NotBefore ?? $_dash
        }
        RequestedAt = {
            $_.RequestedAt ?? $_dash
        }
        Renewable = {
            $_desc = $_.RenewalEligibility
            New-Checkbox -PlainText:$_plain_text -Description $_desc ($_desc -eq 'ELIGIBLE')
        }
        Serial = {
            $_cert_detail_lookup[$_.CertificateArn].Serial
        }
        SignatureAlgorithm = {
            $_cert_detail_lookup[$_.CertificateArn].SignatureAlgorithm
        }
        Status = {
            $_status = $_.Status
            New-Checkbox -PlainText:$_plain_text -Description $_status ($_status -eq 'ISSUED')
        }
        Subject = {
            $_cert_detail_lookup[$_.CertificateArn].Subject
        }
        SubjectAlternativeNames = {
            $_.SubjectAlternativeNameSummaries
        }
        Type = {
            $_.Type
        }
        ValidationChallenge = {
            (
                $_cert_detail_lookup[$_.CertificateArn] |
                Select-Object -ExpandProperty DomainValidationOptions | Sort-Object DomainName | ForEach-Object {
                    $_validation = $_
                    switch ($_validation.ValidationMethod)
                    {
                        'DNS' {
                            $_cname_name  = $_validation.ResourceRecord.Name
                            $_cname_value = $_validation.ResourceRecord.Value
                            "$($_cname_name) = $($_cname_value)"
                        }
                        'Email' {
                            $_email_list = $_.ValidationEmails
                            $_additional = $_email_list.Count - 1
                            $_email_list.Count -gt 1 `
                                ? "$($_email_list[0]) [+$($_additional) more]" `
                                : "$($_email_list[0])"
                        }
                    }
                }
            ) ?? $_dash
        }
        ValidationDomain = {
            (
                $_cert_detail_lookup[$_.CertificateArn] |
                Select-Object -ExpandProperty DomainValidationOptions | Sort-Object DomainName | ForEach-Object {
                    $_.ValidationDomain
                }
            ) ?? $_dash
        }
        ValidationMethod = {
            (
                $_cert_detail_lookup[$_.CertificateArn] |
                Select-Object -ExpandProperty DomainValidationOptions | Sort-Object DomainName | ForEach-Object {
                    $_.ValidationMethod
                }
            ) ?? $_dash
        }
        ValidationStatus = {
            (
                $_cert_detail_lookup[$_.CertificateArn] |
                Select-Object -ExpandProperty DomainValidationOptions | Sort-Object DomainName | ForEach-Object {
                    $_status  = $_.ValidationStatus
                    $_checked = $_status -eq 'SUCCESS'
                    New-Checkbox -PlainText:$_plain_text -Description $_status $_checked
                }
            ) ?? $_dash
        }
    }

    try {
        # Fetch certificates.
        Write-Message -Progress $_cmdlet_name 'Fetching Certificate.'
        $_cert_list = Get-ACMCertificateList -Verbose:$false

        # If there are no certificates to show, exit early.
        if (-not $_cert_list) { return }

        # Fetch certificates details.
        if ($_view -in @('Association', 'Expiry', 'Validation', 'X509')) {
            Write-Message -Progress $_cmdlet_name 'Fetching Certificate details.'
            $_cert_detail_lookup = `
                $_cert_list | Get-ACMCertificateDetail -Verbose:$false | Group-Object -AsHashTable CertificateArn
        }

        # Fetch API domains
        if ($_view -in @('Association')) {
            Write-Message -Progress $_cmdlet_name 'Fetching API Domains.'
            $_api_domain_lookup = @{}
            Get-AG2DomainNameList -Verbose:$false | ForEach-Object {
                foreach ($_config in $_.DomainNameConfigurations)
                {
                    if ($_api_domain_lookup.ContainsKey($_config.CertificateArn)) {
                        $_api_domain_lookup[$_config.CertificateArn] += $_.DomainNameArn
                    } else {
                        $_api_domain_lookup[$_config.CertificateArn] = @($_.DomainNameArn)
                    }
                }
            }
        }
    }
    catch {
        # Remove caught exception emitted into $Error list.
        Pop-ErrorRecord $_

        # Re-throw caught exception.
        $PSCmdlet.ThrowTerminatingError($_)
    }

    # Apply default sort order.
    if ($_group_by -eq 'Type' -and
        -not $PSBoundParameters.Keys.Contains('Exclude') -and
        -not $PSBoundParameters.Keys.Contains('Sort')
    ) {
        $_sort = @(2) # => Sort by CommonName
    }

    # Manufacture the select list, sort list and project list.
    $_select_list, $_sort_list, $_project_list = Get-QueryDefinition `
        -SelectDefinition $_select_definition `
        -ViewDefinition   $_view_definition `
        -View             $_view `
        -GroupBy          $_group_by `
        -Sort             $_sort `
        -Exclude          $_exclude

    # Generate output after sorting and exclusion.
    $_output = $_cert_list `
        | Select-Object $_select_list | Sort-Object $_sort_list | Select-Object $_project_list | Where-Object $_where

    # Print out the output. If -PassThru, put the objects in the pipeline.
    if ($_pass_thru) {
        $_output
    } else {
        if ($global:EnableHtmlOutput) {
            $_output | Format-Html -GroupBy $_group_by | Remove-PSStyle
        } else {
            $_align_left  = @('InUse', 'Renewable', 'Exportable', 'Status', 'ValidationStatus')
            $_align_right = @('RequestedAt', 'IssuedAt', 'ImportedAt', 'NotBefore', 'NotAfter')
            $_output | Format-Column `
                -AlignLeft $_align_left `
                -AlignRight $_align_right `
                -GroupBy $_group_by `
                -PlainText:$_plain_text `
                -NoRowSeparator:$_no_row_separator
        }
    }
}
